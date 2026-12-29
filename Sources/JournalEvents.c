// Replay a bounded slice of Apple's per-volume journal on a worker queue.
// Start at the previous *pre-scan* fence. Later events remain for the next refresh.
#include "Engine.h"
#include <CoreServices/CoreServices.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <dispatch/dispatch.h>
#include <string.h>
#include <stdio.h>
#include <unistd.h>

static bool volume(const char *root,dev_t *dev,char *relative,STFence *fence){
    struct stat st;
    struct statfs fs;
    memset(fence,0,sizeof(*fence));
    if(statfs(root,&fs)||lstat(root,&st)||!S_ISDIR(st.st_mode)||!(fs.f_flags&MNT_LOCAL))return false;
    *dev=st.st_dev;
    char resolved[PATH_MAX];
    if(!realpath(root,resolved))return false;
    const char *path=resolved;
    size_t n=strlen(fs.f_mntonname);
    if(!strncmp(path,fs.f_mntonname,n) && (!path[n]||path[n]=='/'))path+=n;
    else if(strcmp(fs.f_mntonname,"/") && strcmp(fs.f_mntonname,"/System/Volumes/Data"))return false;
    while(*path=='/')path++;
    if(strlcpy(relative,path,PATH_MAX)>=PATH_MAX)return false;
    CFUUIDRef uuid=FSEventsCopyUUIDForDevice(*dev);
    if(!uuid)return false;
    CFUUIDBytes bytes=CFUUIDGetUUIDBytes(uuid);
    memcpy(fence->uuid,&bytes,sizeof(bytes));CFRelease(uuid);
    fence->id=FSEventsGetCurrentEventId();
    return fence->id && fence->id!=kFSEventStreamEventIdSinceNow;
}
bool st_fence(const char *root,STFence *fence) {
    dev_t dev;char relative[PATH_MAX];
    return volume(root,&dev,relative,fence);
}
typedef struct {
    dispatch_semaphore_t done;
    char prefix[PATH_MAX];
    size_t length;
    uint64_t after;
    STChange changed;
    void *context;
    unsigned events;
    int status;
    bool stopped;
} Replay;

static void receive(ConstFSEventStreamRef stream,void *raw,size_t n,void *paths,const FSEventStreamEventFlags flags[],const FSEventStreamEventId ids[]){
    (void)stream;
    Replay *r=raw;
    for(size_t i=0;i<n && !r->stopped;i++){
        uint32_t f=flags[i];
        if(f&kFSEventStreamEventFlagHistoryDone){dispatch_semaphore_signal(r->done);continue;}
        if(f&(kFSEventStreamEventFlagUserDropped|kFSEventStreamEventFlagKernelDropped|kFSEventStreamEventFlagEventIdsWrapped|kFSEventStreamEventFlagRootChanged)){
            r->status=ST_GAP;r->stopped=true;break;
        }
        if(ids[i] && ids[i]<=r->after)continue;
        const char *p=((char**)paths)[i];while(*p=='/')p++;
        if(r->length){
            if(strncmp(p,r->prefix,r->length)||(p[r->length] && p[r->length]!='/')){
                r->status=ST_GAP;r->stopped=true;break;
            }
            p+=r->length;while(*p=='/')p++;
        }
        if(!*p && f&kFSEventStreamEventFlagMustScanSubDirs){r->status=ST_GAP;r->stopped=true;break;}
        if(++r->events>1000000 || strlen(p)>=PATH_MAX){r->status=ST_OVERFLOW;r->stopped=true;break;}
        bool recursive=(f&(kFSEventStreamEventFlagMustScanSubDirs|kFSEventStreamEventFlagMount|kFSEventStreamEventFlagUnmount)) ||
          ((f&kFSEventStreamEventFlagItemIsDir) && (f&(kFSEventStreamEventFlagItemRenamed|kFSEventStreamEventFlagItemChangeOwner)));
        if(!r->changed(r->context,p,recursive,(f&kFSEventStreamEventFlagItemIsDir)!=0)){
            r->status=ST_OVERFLOW;r->stopped=true;break;
        }
    }
    if(r->stopped)dispatch_semaphore_signal(r->done);
}
static void drained(void *ctx){(void)ctx;}
int st_changes(const char *root,const STFence *prior,STFence *next,STChange handler,void *ctx){
    Replay record={.after=prior->id,.changed=handler,.context=ctx};
    dev_t dev;
    if(!volume(root,&dev,record.prefix,next))return ST_UNAVAILABLE;
    if(!prior->id || memcmp(next->uuid,prior->uuid,16) || prior->id>next->id)return ST_RESET;
    record.length=strlen(record.prefix);
    record.done=dispatch_semaphore_create(0);
    dispatch_queue_t queue=dispatch_queue_create("local.tidy.replay",DISPATCH_QUEUE_SERIAL);
    CFStringRef path=CFStringCreateWithFileSystemRepresentation(NULL,record.prefix);
    if(!path){dispatch_release(queue);dispatch_release(record.done);return ST_UNAVAILABLE;}
    CFArrayRef paths=CFArrayCreate(NULL,(const void**)&path,1,&kCFTypeArrayCallBacks);
    FSEventStreamContext context={.info=&record};
    FSEventStreamRef stream=FSEventStreamCreateRelativeToDevice(NULL,receive,&context,dev,paths,prior->id,0.08,
      kFSEventStreamCreateFlagFileEvents|kFSEventStreamCreateFlagWatchRoot|kFSEventStreamCreateFlagFullHistory);
    CFRelease(paths);CFRelease(path);
    int code=ST_UNAVAILABLE;
    if(stream){
        FSEventStreamSetDispatchQueue(stream,queue);
        if(FSEventStreamStart(stream)){
            bool timedOut=dispatch_semaphore_wait(record.done,dispatch_time(DISPATCH_TIME_NOW,20*NSEC_PER_SEC))!=0;
            // Collect the tail the daemon may deliver as live events just
            // after HistoryDone. The persisted fence remains earlier.
            if(!timedOut)FSEventStreamFlushSync(stream);
            FSEventStreamStop(stream);
            code=timedOut?ST_TIMEOUT:0;
        }
        FSEventStreamInvalidate(stream);
        dispatch_sync_f(queue,NULL,drained);
        FSEventStreamRelease(stream);
        if(!code)code=record.status;
    }
    dispatch_release(queue);dispatch_release(record.done);
    return code;
}
