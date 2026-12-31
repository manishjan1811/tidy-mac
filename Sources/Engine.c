#include "Engine.h"
#include <sys/attr.h>
#include <sys/vnode.h>
#include <sys/stat.h>
#include <sys/mount.h>
#include <sys/mman.h>
#include <fcntl.h>
#include <unistd.h>
#include <dirent.h>
#include <errno.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>

struct STIndex {
    STNode *nodes;
    char *names;
    uint32_t count, used, capacity, space;
    uint64_t *links;
    size_t linkCap, linkCount;
    dev_t dev;
    STProgress progress;
    void *context;
    bool stop;
    STFence fence;
    void *delta;
    uint32_t *origin; // original baseline row, or UINT32_MAX for a replaced row
    uint64_t baseline;
    struct statfs *virtuals;
    int virtualCount;
    uint32_t retries,recovered;
    bool privateMerge; // never set on a snapshot shared with the UI
    bool mapped; // fixed-size, immutable snapshot arrays
};
// Snapshot the kernel mount table once per index. MNT_NOWAIT does not
// ask a remote server to refresh mount statistics. Do not probe an autofs
// target merely to find out what it is.
static STIndex *new_index(void) {
    STIndex *s=calloc(1,sizeof(*s));
    if(!s)return NULL;
    int count=getfsstat(NULL,0,MNT_NOWAIT);
    if(count<=0 || count>32768)return s;
    int capacity=count+8;
    struct statfs *all=calloc(capacity,sizeof(*all));
    if(!all)return s;
    count=getfsstat(all,(int)(capacity*sizeof(*all)),MNT_NOWAIT);
    for(int j=0;j<count && j<capacity;j++){
        const char *type=all[j].f_fstypename;
        if(!strcmp(type,"autofs") || !strcmp(type,"devfs") || !strcmp(type,"fdesc") || !strcmp(type,"volfs"))
            all[s->virtualCount++]=all[j];
    }
    if(s->virtualCount)s->virtuals=all;else free(all);
    return s;
}
bool st_is_virtual(const STIndex *s,const char *path){
    if(!s || !path)return false;
    for(int i=0;i<s->virtualCount;++i)
        if(!strcmp(path,s->virtuals[i].f_mntonname))return true;
    return false;
}
uint32_t st_retries(const STIndex *s){return s->retries;}
uint32_t st_recovered(const STIndex *s){return s->recovered;}
static bool transient(int code){
    return code==EINTR || code==EAGAIN || code==ESTALE || code==ETIMEDOUT;
}
#ifdef ST_TEST
static const char *testName;
static int testCode,testRemaining;
void st_test_open_error(const char *name,int code,int times){
    testName=name;testCode=code;testRemaining=times;
}
#endif
static int open_directory(int fd,const char *name){
#ifdef ST_TEST
    if(testRemaining>0 && !strcmp(name,testName)){testRemaining--;errno=testCode;return -1;}
#endif
    return openat(fd,name,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
}

const STNode *st_nodes(STIndex *s){ return s->nodes; }
const char *st_name(STIndex *s,uint32_t i){ return s->names + s->nodes[i].offset; }
bool st_matches(STIndex *s,uint32_t i,const char *q){return strcasestr(st_name(s,i),q)!=NULL;}
uint32_t st_count(STIndex *s){ return s->count; }
// Avoid retaining hundreds of MiB in the malloc cache after merging a snapshot.
// Live scanner buffers still use realloc. Loaded indexes are never resized.
static void *snapshot_memory(size_t size,bool mapped) {
    if(!mapped)return malloc(size);
    void *p=mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANON,-1,0);
    return p==MAP_FAILED ? NULL:p;
}
static void release_names(STIndex *s){
    if(s->mapped && s->names)munmap(s->names,s->space);
    else free(s->names);
    s->names=NULL;
}
void st_free(STIndex *s){
    if(!s)return;
    release_names(s);
    if(s->mapped && s->nodes)munmap(s->nodes,sizeof(STNode)*s->count);
    else free(s->nodes);
    free(s->virtuals);free(s->origin);free(s->links);free(s);
}

static bool insert(uint64_t *table, size_t cap, uint64_t id) {
    size_t p=(id*11400714819323198485ull) & (cap-1);
    while(table[p] && table[p]!=id) p=(p+1)&(cap-1);
    if(table[p]) return false;
    table[p]=id; return true;
}
static bool firstLink(STIndex *s,uint64_t ino){
    if(s->linkCount*2>=s->linkCap){
        size_t cap=s->linkCap? s->linkCap*2 : 1024;
        uint64_t *a=calloc(cap,sizeof(uint64_t));
        if(!a){s->stop=true;return false;}
        for(size_t i=0;i<s->linkCap;i++) if(s->links[i]) insert(a,cap,s->links[i]);
        free(s->links); s->links=a; s->linkCap=cap;
    }
    if(!insert(s->links,s->linkCap,ino)) return false;
    s->linkCount++; return true;
}

static bool suffix(const char *name,const char *ext){
    size_t n=strlen(name),e=strlen(ext);
    return n>=e && strcasecmp(name+n-e,ext)==0;
}
static uint8_t classify(const char *name, const char *p, bool dir, uint8_t up){
    if(up==ST_BIN || up==ST_APPS) return up;
    if(dir){
        if(!strcmp(name,".Trash") || !strcmp(name,".Trashes")) return ST_BIN;
        if(!strcmp(name,"Caches") || !strcmp(name,".cache") || !strcmp(name,"_cacache") ||
           !strcmp(name,"Cache") || !strcmp(name,"Code Cache") || !strcmp(name,"GPUCache") ||
           (!strcmp(name,"cache") && up==ST_CODEX) ||
           (!strcmp(name,"C") && strstr(p,"/var/folders/"))) return ST_CACHE;
        if(suffix(p,"/private/tmp") || suffix(p,"/private/var/tmp") || !strcmp(name,".TemporaryItems") ||
           (!strcmp(name,"T") && strstr(p,"/var/folders/")) ||
           ((!strcmp(name,"tmp") || !strcmp(name,".tmp")) && up==ST_CODEX)) return ST_TEMP;
        if(!strcmp(name,"Logs") || (!strcmp(name,"log") && up==ST_CODEX)) return ST_LOG;
        if(up==ST_TEMP || up==ST_CACHE || up==ST_LOG || up==ST_BUILD || up==ST_DEPS) return up;
        if(!strcmp(name,"node_modules") || !strcmp(name,".venv") || !strcmp(name,"Pods")) return ST_DEPS;
        if(!strcmp(name,"DerivedData") || !strcmp(name,".next") || !strcmp(name,".build") ||
           !strcmp(name,".turbo") || !strcmp(name,".gradle") || !strcmp(name,".parcel-cache")) return ST_BUILD;
        if(!strcmp(name,".codex") || !strcasecmp(name,"Codex") || !strcasecmp(name,"com.openai.codex")) return ST_CODEX;
        if(!strcasecmp(name,"ChatGPT") || !strcasecmp(name,"com.openai.chat") ||
           !strcmp(name,".ollama") || !strcmp(name,".lmstudio") || !strcmp(name,".claude")) return ST_AI;
        if(suffix(name,".app") || !strcmp(name,"Applications")) return ST_APPS;
        if(!strcmp(name,"Application Support") || !strcmp(name,"Containers") ||
           !strcmp(name,"Group Containers") || !strcmp(name,"MobileSync")) return ST_SUPPORT;
        if(!strcmp(name,"Developer") || !strcmp(name,".npm") || !strcmp(name,".cargo") ||
           !strcmp(name,".docker") || !strcmp(name,".git") || !strcmp(name,".nvm")) return ST_DEV;
        if(!strcmp(name,"Library") || !strcmp(name,"System") || !strcmp(name,"private")) return ST_LIB;
        if(!strcmp(name,"Mobile Documents") || !strcmp(name,"CloudStorage")) return ST_MISC;
    } else if(up==ST_MISC){
        const char *e=strrchr(name,'.');
        if(e){
            const char *media[]={".mp4",".mov",".mkv",".m4v",".avi",".webm",".mp3",".wav",".heic",".jpg",".jpeg",".png",".psd",".m4a",".dng",NULL};
            const char *arch[]={".zip",".dmg",".pkg",".tar",".gz",".rar",".7z",".iso",".xz",NULL};
            for(int i=0;media[i];i++) if(!strcasecmp(e,media[i]))return ST_MEDIA;
            for(int i=0;arch[i];i++) if(!strcasecmp(e,arch[i]))return ST_ARCHIVE;
        }
    }
    return up;
}

typedef struct { uint64_t ino; int64_t size,alloc,mtime; uint32_t uid,links,flags; dev_t dev; unsigned type,err; } Meta;
static Meta read_meta(int fd, const char *name) {
    struct stat st;
    if(fstatat(fd,name,&st,AT_SYMLINK_NOFOLLOW)) return (Meta){.err=errno};
    return (Meta){st.st_ino, st.st_size, st.st_blocks*512, st.st_mtimespec.tv_sec, st.st_uid, st.st_nlink,st.st_flags,st.st_dev,
        S_ISDIR(st.st_mode)?VDIR:S_ISREG(st.st_mode)?VREG:S_ISLNK(st.st_mode)?VLNK:VNON,0};
}
static Meta metadata(STIndex *s,int fd,const char *name){
    Meta m=read_meta(fd,name);
    if(transient(m.err)){
        if(s)s->retries++;
        m=read_meta(fd,name);
        if(s && !m.err)s->recovered++;
    }
    return m;
}
static void walk(STIndex *,int,char *,size_t,uint32_t,unsigned);
#include "Delta.inc"
static void reconcile(STIndex *,int,char *,size_t,uint32_t,unsigned,uint32_t);
static void visit(STIndex *s,int fd,char *path,size_t len,const char *name,Meta m,uint32_t parent,unsigned depth){
    size_t n=strlen(name)+1;
    Delta *d=s->delta;
    uint32_t prior=absent;
    if(d){
        if(!s->count)prior=0;
        else if(m.type==VDIR && d->parent!=absent){
            prior=lookup(d,d->parent,name);
            if(prior!=absent){
                const STNode *original=&d->old->nodes[prior];
                if(original->ino!=m.ino || original->issue || m.dev!=s->dev ||
                   !!(original->flags&ST_CLOUD)!=!!(m.flags&SF_DATALESS) ||
                   (d->marks[prior]&TREE_DIRTY))prior=absent;
                else if(!(d->marks[prior]&(CHILD_DIRTY|LIST_DIRTY|ROW_DIRTY)) && original->modified==m.mtime && original->uid==m.uid){
                    reuse_branch(s,prior,parent);return;
                }else if(original->modified!=m.mtime && !(d->marks[prior]&CHILD_DIRTY))d->marks[prior]|=LIST_DIRTY;
            }
        }
        d->stats->visited++;
    }
    if(depth>500 || !reserve(s,s->count+1,s->used+(uint32_t)n)){s->stop=true;return;}
    uint32_t i=s->count++;
    if(d)s->origin[i]=absent;
    STNode node={.parent=parent,.offset=s->used,.uid=m.uid,.ino=m.ino,.modified=m.mtime,.issue=m.err};
    memcpy(s->names+s->used,name,n);s->used+=n;
    node.flags=m.type==VDIR?ST_DIR:m.type==VREG?ST_FILE:m.type==VLNK?ST_LINK:0;
    if(m.flags & SF_DATALESS) node.flags|=ST_CLOUD;
    if(m.dev!=s->dev && !m.err) node.flags|=ST_MOUNT;
    if(i){
        if(len+n+1>PATH_MAX){node.issue=ENAMETOOLONG;}
        else {path[len]='/';memcpy(path+len+1,name,n);}
    }
    if(m.type==VDIR && !node.issue && st_is_virtual(s,path))node.flags|=ST_MOUNT;
    node.kind=classify(name,path,m.type==VDIR,i?s->nodes[parent].kind:ST_MISC);
    if(node.kind==ST_BIN) node.flags|=ST_TRASH;
    if(m.type==VREG && !(node.flags&ST_MOUNT)){
        node.logical=m.size;
        if(m.links>1){node.flags|=ST_HARD;if(d)firstLink(s,m.ino);}
        if(d || m.links<=1 || firstLink(s,m.ino)) node.bytes=m.alloc;
    }
    if(node.issue || node.flags&(ST_CLOUD|ST_MOUNT))node.flags|=ST_PART;
    if(i && (m.type==VDIR || m.type==VREG)) {
        if(!strcmp(name,".git") || !strcmp(name,"package.json") || !strcmp(name,"pyproject.toml") ||
           !strcmp(name,"Cargo.toml") || !strcmp(name,"Package.swift") || !strcmp(name,"go.mod") ||
           !strcmp(name,"requirements.txt") || !strcmp(name,"pubspec.yaml") || !strcmp(name,"settings.gradle") ||
           suffix(name,".xcodeproj")) s->nodes[parent].project=1;
        else if(suffix(name,".prproj") || suffix(name,".drp") || suffix(name,".aep") || suffix(name,".fcpbundle") ||
                suffix(name,".blend") || suffix(name,".logicx") || suffix(name,".fcpxml")) s->nodes[parent].project=2;
    }
    s->nodes[i]=node;
    uint32_t progress=d?d->stats->visited:i;
    if((progress%2048)==0 && s->progress && !s->progress(s->context,progress,path))s->stop=true;
    if(!s->stop && m.type==VDIR && !(node.flags&ST_PART)){
        const char *entry=i?name:path;
        int child=open_directory(fd,entry);
        bool retried=child<0 && transient(errno);
        if(retried){s->retries++;child=open_directory(fd,entry);}
        if(child<0){s->nodes[i].issue=errno;s->nodes[i].flags|=ST_PART;}
        else{
            struct stat check;
            int rc=fstat(child,&check);
            if(rc<0 && !retried && transient(errno)){
                retried=true;s->retries++;rc=fstat(child,&check);
            }
            if(rc<0){
                s->nodes[i].issue=errno;s->nodes[i].flags|=ST_PART;
            }else if(check.st_dev!=m.dev){
                // Mount changed between bulk listing and open. Never descend.
                s->nodes[i].flags|=ST_MOUNT|ST_PART;
            }else if(check.st_ino!=m.ino || !S_ISDIR(check.st_mode)){
                // Never accept an object substituted after enumeration.
                s->nodes[i].issue=ESTALE;s->nodes[i].flags|=ST_PART;
            }else{
                if(retried)s->recovered++;
                if(d)reconcile(s,child,path,strlen(path),i,depth+1,prior);
                else walk(s,child,path,strlen(path),i,depth+1);
            }
            close(child);
        }
    }
    if(s->nodes[i].issue || (s->nodes[i].flags & ST_MOUNT)) s->nodes[i].unreadable=1;
    s->nodes[i].end=s->count;
    if(i){
        s->nodes[parent].unreadable|=s->nodes[i].unreadable;
        s->nodes[parent].bytes+=s->nodes[i].bytes;
        s->nodes[parent].logical+=s->nodes[i].logical;
        s->nodes[parent].flags|=s->nodes[i].flags&ST_PART;
        path[len]=0;
    }
}

// macOS packs attributes at four-byte alignment. Only consume fields returned for this entry.
#define READ_TO(dest) do { if (p+sizeof(dest)>limit)goto bad; memcpy(&(dest),p,sizeof(dest)); p+=sizeof(dest); } while(0)
static void walk(STIndex *s,int fd,char *path,size_t len,uint32_t parent,unsigned depth){
    struct attrlist al={.bitmapcount=ATTR_BIT_MAP_COUNT,
        .commonattr=ATTR_CMN_RETURNED_ATTRS|ATTR_CMN_ERROR|ATTR_CMN_NAME|ATTR_CMN_DEVID|ATTR_CMN_OBJTYPE|ATTR_CMN_MODTIME|ATTR_CMN_OWNERID|ATTR_CMN_FLAGS|ATTR_CMN_FILEID,
        .fileattr=ATTR_FILE_LINKCOUNT|ATTR_FILE_TOTALSIZE|ATTR_FILE_ALLOCSIZE};
    const size_t cap=32768;
    char *buf=malloc(cap);
    if(!buf){s->stop=true;return;}
    bool started=false;
    while(!s->stop){
        int count=getattrlistbulk(fd,&al,buf,cap,0);
        if(count<0 && !started && (errno==EINTR || errno==EAGAIN)){
            s->retries++;
            count=getattrlistbulk(fd,&al,buf,cap,0);
            if(count>=0)s->recovered++;
        }
        if(!count) break;
        if(count<0){
            if(started || (errno!=ENOTSUP && errno!=EINVAL && errno!=ENOSYS))goto bad;
            int copy=dup(fd);
            DIR *d=copy<0?NULL:fdopendir(copy);
            if(!d){if(copy>=0)close(copy);goto bad;}
            while(!s->stop){
                errno=0;
                struct dirent *e=readdir(d);
                if(!e){int err=errno;closedir(d);d=NULL;if(err){errno=err;goto bad;} break;}
                if(!strcmp(e->d_name,".") || !strcmp(e->d_name,".."))continue;
                visit(s,fd,path,len,e->d_name,metadata(s,fd,e->d_name),parent,depth);
            }
            if(d)closedir(d);
            break;
        }
        started=true;
        char *next=buf;
        for(int i=0;i<count && !s->stop;i++){
            errno=EIO;
            char *p=next,*limit=buf+cap;
            uint32_t length;READ_TO(length);
            if(length<4 || length>(size_t)(limit-next)) goto bad;
            next+=length; limit=next;
            attribute_set_t got; READ_TO(got);
            Meta m={0}; attrgroup_t c=got.commonattr, f=got.fileattr;
            if(c&ATTR_CMN_ERROR)READ_TO(m.err);
            if(!(c&ATTR_CMN_NAME))goto bad;
            attrreference_t ref; char *base=p;READ_TO(ref);
            if(ref.attr_dataoffset<0 || ref.attr_dataoffset>=limit-base)goto bad;
            const char *name=base+ref.attr_dataoffset;
            if(!memchr(name,0,limit-name) || strchr(name,'/') || !name[0])goto bad;
            if(!strcmp(name,".") || !strcmp(name,".."))continue;
            if(c&ATTR_CMN_DEVID)READ_TO(m.dev);
            if(c&ATTR_CMN_OBJTYPE)READ_TO(m.type);
            if(c&ATTR_CMN_MODTIME){ struct timespec t; READ_TO(t);m.mtime=t.tv_sec; }
            if(c&ATTR_CMN_OWNERID)READ_TO(m.uid);
            if(c&ATTR_CMN_FLAGS)READ_TO(m.flags);
            if(c&ATTR_CMN_FILEID)READ_TO(m.ino);
            if(f&ATTR_FILE_LINKCOUNT)READ_TO(m.links);
            if(f&ATTR_FILE_TOTALSIZE)READ_TO(m.size);
            if(f&ATTR_FILE_ALLOCSIZE)READ_TO(m.alloc);
            if(m.err || ((c|ATTR_CMN_ERROR)!=al.commonattr) || (m.type==VREG && f!=al.fileattr))m=metadata(s,fd,name);
            visit(s,fd,path,len,name,m,parent,depth);
        }
    }
    free(buf); return;
bad:
    s->nodes[parent].issue=errno?errno:EIO;
    s->nodes[parent].flags|=ST_PART;
    free(buf);
}
STIndex *st_scan(const char *root, STProgress progress, void *ctx){
    char path[PATH_MAX];
    if(strlcpy(path,root,sizeof(path))>=sizeof(path))return NULL;
    STIndex *s=new_index(); if(!s)return NULL;
    Meta m=metadata(s,AT_FDCWD,path);
    s->dev=m.dev; s->progress=progress; s->context=ctx;
    st_fence(root,&s->fence);
    const char *base=strrchr(root,'/');
    visit(s,AT_FDCWD,path,strlen(path),base && base[1]?base+1:root,m,0,0);
    free(s->links);s->links=NULL;
    if(s->stop){st_free(s);return NULL;}
    return s;
}

#include <zlib.h>
#include <time.h>
typedef struct {
    uint32_t magic,version,stride,count,used;
    dev_t device;
    uint64_t inode;
    int64_t timestamp;
    char root[PATH_MAX];
} STHeader;

bool st_save(STIndex *s,const char *file,const char *root,int64_t timestamp) {
    if(!s || !s->count || !s->used || !s->nodes[0].ino || s->nodes[0].issue || !(s->nodes[0].flags&ST_DIR))return false;
    STHeader h={.magic=0x54594459,.version=2,.stride=sizeof(STNode),.count=s->count,.used=s->used,
        .device=s->dev,.inode=s->nodes[0].ino,.timestamp=timestamp};
    if(strlcpy(h.root,root,sizeof(h.root))>=sizeof(h.root))return false;
    char tmp[PATH_MAX];
    if(snprintf(tmp,sizeof(tmp),"%s.XXXXXX",file)>=(int)sizeof(tmp))return false;
    int fd=mkstemp(tmp);
    if(fd<0)return false;
    gzFile gz=gzdopen(fd,"wb1");
    if(!gz){close(fd); unlink(tmp);return false;}
    gzbuffer(gz,262144);
    unsigned bytes=s->count*sizeof(STNode);
    bool ok=gzwrite(gz,&h,sizeof(h))==sizeof(h) && gzwrite(gz,&s->fence,sizeof(s->fence))==sizeof(s->fence) && gzwrite(gz,s->nodes,bytes)==(int)bytes &&
        gzwrite(gz,s->names,s->used)==(int)s->used;
    if(gzclose(gz)!=Z_OK)ok=false;
    if(ok && rename(tmp,file)==0)return true;
    unlink(tmp);return false;
}

// Check every offset, subtree boundary and component before Swift receives the index.
static bool validate_tree(STIndex *s) {
    uint32_t pos=0,stack[502],depth=0;
    if(s->nodes[0].end!=s->count || !(s->nodes[0].flags&ST_DIR) || s->nodes[0].parent!=0)return false;
    for(uint32_t i=0;i<s->count;i++){
        STNode *n=&s->nodes[i];
        if(n->offset!=pos || pos>=s->used || n->kind<1 || n->kind>ST_MISC || n->end<=i || n->end>s->count ||
            n->bytes<0 || n->logical<0 || n->modified< -63000000000LL || n->modified>253402300799LL)return false;
        const char *name=s->names+pos;
        const char *end=memchr(name,0,s->used-pos);
        if(!end || end==name || end-name>=PATH_MAX || (i && strchr(name,'/')) || !strcmp(name,".") || !strcmp(name,".."))return false;
        pos+=(uint32_t)(end-name+1);
        while(depth && s->nodes[stack[depth-1]].end==i)depth--;
        if(i && (!depth || n->parent!=stack[depth-1] || n->end>s->nodes[n->parent].end))return false;
        if(n->flags&ST_DIR){
            if(depth>500)return false;
            stack[depth++]=i;
        }else if(n->end!=i+1)return false;
    }
    return pos==s->used;
}

STIndex *st_load(const char *file,const char *root,int64_t *timestamp) {
    int fd=open(file,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK);
    if(fd<0)return NULL;
    struct stat info,base;
    if(fstat(fd,&info) || !S_ISREG(info.st_mode) || info.st_uid!=getuid() || (info.st_mode&0077) ||
        lstat(root,&base) || !S_ISDIR(base.st_mode)){close(fd);return NULL;}
    gzFile gz=gzdopen(fd,"rb");
    if(!gz){close(fd);return NULL;}
    gzbuffer(gz,262144);
    STIndex *s=NULL;
    STHeader h;
    char extra;
    if(gzread(gz,&h,sizeof(h))!=sizeof(h) || h.magic!=0x54594459 || (h.version!=1 && h.version!=2) || h.stride!=sizeof(STNode)
        || !h.count || h.count>12000000 || !h.used || h.used>1000000000 || h.device!=base.st_dev ||
        h.inode!=base.st_ino || h.timestamp<=0 || h.timestamp>time(NULL)+300 || !memchr(h.root,0,sizeof(h.root)) ||
        strcmp(h.root,root))goto bad;
    s=new_index();if(!s)goto bad;
    if(h.version==2 && gzread(gz,&s->fence,sizeof(s->fence))!=sizeof(s->fence))goto bad;
    s->count=h.count;s->used=h.used;s->dev=h.device;
    unsigned bytes=s->count*sizeof(STNode);
    s->mapped=bytes>=8*1024*1024;s->space=h.used;
    s->nodes=snapshot_memory(bytes,s->mapped);s->names=snapshot_memory(s->space,s->mapped);
    if(!s->nodes || !s->names || gzread(gz,s->nodes,bytes)!=(int)bytes ||
       gzread(gz,s->names,s->used)!=(int)s->used || gzread(gz,&extra,1)!=0 || !gzeof(gz))goto bad;
    if(gzclose(gz)!=Z_OK || s->nodes[0].ino!=h.inode || !validate_tree(s)){st_free(s);return NULL;}
    *timestamp=h.timestamp;
    return s;
bad:
    gzclose(gz);st_free(s);return NULL;
}

// Re-read only direct listings that the journal invalidated. A branch marked
// CHILD_DIRTY needs a path to the changed descendant, not a new enumeration.
static void reconcile(STIndex *s,int fd,char *path,size_t len,uint32_t parent,unsigned depth,uint32_t prior){
    Delta *d=s->delta;
    const uint32_t previous=d->parent;
    d->parent=prior;
    // A case-only rename on a case-insensitive volume resolves both names.
    // Reconcile that single directory in bulk rather than duplicating a row.
    if(prior!=absent && d->added[prior%4096] && !(d->marks[prior]&LIST_DIRTY)){
        for(Added *e=d->added[prior%4096];e;e=e->next){
            if(e->parent!=prior)continue;
            for(uint32_t j=prior+1;j<d->old->nodes[prior].end;j=d->old->nodes[j].end){
                if((d->marks[j]&(ROW_DIRTY|TREE_DIRTY|LIST_DIRTY)) && !strcasecmp(e->name,st_name(d->old,j))){d->marks[prior]|=LIST_DIRTY;break;}
            }
            if(d->marks[prior]&LIST_DIRTY)break;
        }
    }
    if(prior==absent || d->marks[prior]&(LIST_DIRTY|MARKER_CHANGED)){
        if(prior!=absent && !prepare_map(d,prior)){s->stop=true;return;}
        d->stats->directories++;
        walk(s,fd,path,len,parent,depth);
    }else{
        STIndex *base=d->old;
        s->nodes[parent].project=base->nodes[prior].project;
        for(uint32_t j=prior+1;j<base->nodes[prior].end && !s->stop;j=base->nodes[j].end){
            if(!(d->marks[j]&(CHILD_DIRTY|LIST_DIRTY|TREE_DIRTY|ROW_DIRTY))){
                reuse_branch(s,j,parent);
            }else{
                const char *name=st_name(base,j);
                Meta m=metadata(s,fd,name);
                if(m.err==ENOENT)continue;
                visit(s,fd,path,len,name,m,parent,depth);
            }
        }
        for(Added *e=d->added[prior%4096];e && !s->stop;e=e->next){
            if(e->parent!=prior)continue;
            Meta m=metadata(s,fd,e->name);
            if(m.err==ENOENT)continue;
            visit(s,fd,path,len,e->name,m,parent,depth);
        }
    }
    d->parent=previous;
}

static bool has_ino(const STIndex *s,uint64_t id){
    if(!s->linkCap || !id)return false;
    size_t p=(id*11400714819323198485ull)&(s->linkCap-1);
    while(s->links[p] && s->links[p]!=id)p=(p+1)&(s->linkCap-1);
    return s->links[p]!=0;
}
static bool full_name(const STIndex *s,const char *root,uint32_t i,char *path){
    uint32_t parts[502];unsigned n=0;
    while(i && n<502){parts[n++]=i;i=s->nodes[i].parent;}
    if(i||strlcpy(path,root,PATH_MAX)>=PATH_MAX)return false;
    while(n){
        if(strlcat(path,"/",PATH_MAX)>=PATH_MAX||strlcat(path,st_name((STIndex*)s,parts[--n]),PATH_MAX)>=PATH_MAX)return false;
    }
    return true;
}
// Deleting the first name of a hard-linked file may transfer allocation to a
// name in an otherwise untouched folder. Recheck just those linked identities.
static bool reconcile_links(STIndex *s,const char *root,Delta *d){
    STIndex affected={0};
    for(uint32_t i=0;i<d->old->count;i++){
        if(d->marks[i]&REUSED)continue;
        const STNode *n=&d->old->nodes[i];
        if(n->flags&ST_HARD)firstLink(&affected,n->ino);
    }
    // No lookup or hard-link discovery reads the old rows after this point.
    free(d->slots);d->slots=NULL;
    if(!materialize(s,d)){free(affected.links);return false;}
    // Fresh hard links were collected while visiting the changed listings.
    for(size_t i=0;i<s->linkCap;i++)if(s->links[i])firstLink(&affected,s->links[i]);
    free(s->links);s->links=NULL;s->linkCount=s->linkCap=0;
    if(affected.stop || !affected.linkCount){free(affected.links);return !affected.stop;}
    bool ok=true;
    for(uint32_t i=1;i<s->count && !s->stop;i++){
        STNode *n=&s->nodes[i];
        if(!(n->flags&ST_FILE) || !has_ino(&affected,n->ino))continue;
        char p[PATH_MAX];
        if(!full_name(s,root,i,p)){ok=false;break;}
        if(!strncmp(p,"/var/",5)||!strncmp(p,"/tmp/",5)){
            size_t n=strlen(p);
            if(n+9>sizeof(p)){ok=false;break;}
            memmove(p+8,p,n+1);memcpy(p,"/private",8);
        }
        int fd=open(p,O_EVTONLY|O_CLOEXEC|O_NOFOLLOW_ANY);
        struct stat st;
        if(fd<0 || fstat(fd,&st) || st.st_dev!=s->dev || st.st_ino!=n->ino || !S_ISREG(st.st_mode)){
            if(fd>=0)close(fd);
            ok=false;break;
        }
        close(fd);
        int64_t size=firstLink(s,n->ino)?st.st_blocks*512:0;
        int64_t delta=size-n->bytes,logical=st.st_size-n->logical;
        s->origin[i]=absent;
        n->bytes=size;n->logical=st.st_size;n->uid=st.st_uid;n->modified=st.st_mtimespec.tv_sec;
        if(st.st_nlink<2)n->flags&=~ST_HARD;else n->flags|=ST_HARD;
        for(uint32_t j=n->parent;;j=s->nodes[j].parent){
            s->origin[j]=absent;
            s->nodes[j].bytes+=delta;s->nodes[j].logical+=logical;
            if(!j)break;
        }
    }
    free(affected.links);
    return ok && !s->stop;
}
bool st_tracked(STIndex *s){return s && s->fence.id;}
static STIndex *merge(STIndex *base,const char *root,STProgress callback,void *ctx,STUpdate *stats,
                      const char *manual,size_t length,const uint32_t *redo,uint32_t redoCount){
    memset(stats,0,sizeof(*stats));
    if(!base || (!manual && !base->fence.id)){stats->status=ST_NOBASE;return NULL;}
    char path[PATH_MAX];
    Meta m=metadata(NULL,AT_FDCWD,root);
    if(strlcpy(path,root,sizeof(path))>=PATH_MAX || m.err || m.dev!=base->dev || m.ino!=base->nodes[0].ino ||
       m.type!=VDIR || (m.flags&SF_DATALESS)){stats->status=ST_IDENTITY;return NULL;}
    Delta d={.old=base,.stats=stats,.parent=absent,.progress=callback,.ctx=ctx};
    d.marks=calloc(base->count,1);d.added=calloc(4096,sizeof(Added*));
    STIndex *s=new_index();
    if(!d.marks || !d.added || !s){if(!stats->status)stats->status=ST_INCOMPLETE;goto done;}
    s->dev=m.dev;s->context=ctx;s->progress=callback;s->delta=&d;
    s->baseline=base->origin?base->baseline:base->fence.id;
    if(manual){
        for(size_t i=0;i<length;){
            size_t n=strnlen(manual+i,length-i);
            if(n==length-i || !mark_event(&d,manual+i,false,false)){if(!stats->status)stats->status=ST_INCOMPLETE;goto done;}
            i+=n+1;
        }
    }else{
        int status=st_changes(root,&base->fence,&s->fence,mark_event,&d);
        if(status){if(!stats->status)stats->status=status;goto done;}
    }
    if(callback && !callback(ctx,0,"Applying changes")){stats->status=ST_INTERRUPTED;goto done;}
    // Explicitly requested rechecks share the normal journal reconciliation.
    // Reopen from the root by descriptor, never by an untrusted saved path.
    bool forced=false;
    for(uint32_t j=0;j<redoCount;j++){
        uint32_t i=redo[j];
        if(!i || i>=base->count || !base->nodes[i].issue || (base->nodes[i].flags&(ST_CLOUD|ST_MOUNT)))continue;
        if((j%1024)==0 && callback && !callback(ctx,0,"Rechecking skipped paths")){
            stats->status=ST_INTERRUPTED;goto done;
        }
        forced=true;
        d.marks[i]|=TREE_DIRTY;
        while(i){
            i=base->nodes[i].parent;
            d.marks[i]|=CHILD_DIRTY;
        }
    }
    if(!forced && !stats->events && base->nodes[0].modified==m.mtime){
        stats->reused=base->count;
        st_free(s);s=NULL;
        goto done;
    }
    if(base->nodes[0].modified!=m.mtime && !(d.marks[0]&CHILD_DIRTY))d.marks[0]|=LIST_DIRTY;
    if(!reserve(s,base->count,base->used)){if(!stats->status)stats->status=ST_INCOMPLETE;goto done;}
    const char *leaf=strrchr(root,'/');
    visit(s,AT_FDCWD,path,strlen(path),leaf && leaf[1]?leaf+1:root,m,0,0);
    if(s->stop || !s->count || s->nodes[0].issue || !reconcile_links(s,root,&d) || !validate_tree(s)){
        if(!stats->status)stats->status=ST_INCOMPLETE;goto done;
    }
    free(s->links);s->links=NULL;s->delta=NULL;
done:
    if(d.added){
        for(size_t k=0;k<4096;k++){
            Added *e=d.added[k];
            while(e){Added *next=e->next;free(e);e=next;}
        }
        free(d.added);
    }
    free(d.runs);free(d.slots);free(d.marks);
    if(stats->status){st_free(s);return NULL;}
    return s;
}
// Only accepts a newly loaded, exclusive snapshot. Ownership is consumed
// even on cancellation. The disk files are read-only and remain authoritative.
STIndex *st_consume_snapshot(STIndex *base,const char *root,STProgress cb,void *ctx,STUpdate *stats,bool *unchanged){
    *unchanged=false;
    if(base)base->privateMerge=true;
    STIndex *out=merge(base,root,cb,ctx,stats,NULL,0,NULL,0);
    if(!out && !stats->status && base){
        base->privateMerge=false;*unchanged=true;return base;
    }
    st_free(base);return out;
}
STIndex *st_refresh(STIndex *base,const char *path,STProgress cb,void *ctx,STUpdate *stats){
    return merge(base,path,cb,ctx,stats,NULL,0,NULL,0);
}
STIndex *st_recheck(STIndex *base,const char *path,STProgress cb,void *ctx,STUpdate *stats,const uint32_t *ids,uint32_t count){
    return merge(base,path,cb,ctx,stats,NULL,0,ids,count);
}
#ifdef ST_TEST
STIndex *st_test_merge(STIndex *base,const char *path,STProgress cb,void *ctx,STUpdate *stats,const char *events,size_t n){
    return merge(base,path,cb,ctx,stats,events,n,NULL,0);
}
STIndex *st_test_recheck(STIndex *base,const char *path,STUpdate *stats,const uint32_t *ids,uint32_t count){
    return merge(base,path,NULL,NULL,stats,"",0,ids,count);
}
#endif

// A single cumulative patch references runs of unchanged rows in the full
// snapshot. Rotating it never rewrites every saved filename on a small edit.
typedef struct {uint32_t first,amount;} SegmentRef;
static gzFile open_private(const char *path) {
    int fd=open(path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK);
    if(fd<0)return NULL;
    struct stat info;
    if(fstat(fd,&info)||!S_ISREG(info.st_mode)||info.st_uid!=getuid()||(info.st_mode&0077)){close(fd);return NULL;}
    gzFile f=gzdopen(fd,"rb");
    if(!f)close(fd);
    return f;
}
bool st_save_patch(STIndex *s,const char *base,const char *output,const char *root,int64_t stamp){
    if(!s->origin || !s->baseline || !s->fence.id || s->nodes[0].issue)return false;
    gzFile b=open_private(base);
    if(!b)return false;
    STHeader h;STFence start;
    bool ok=gzread(b,&h,sizeof(h))==sizeof(h) && h.magic==0x54594459 && h.version==2 &&
        h.stride==sizeof(STNode) && h.device==s->dev && h.inode==s->nodes[0].ino &&
        !strncmp(h.root,root,sizeof(h.root)) && gzread(b,&start,sizeof(start))==sizeof(start) &&
        start.id==s->baseline && !memcmp(start.uuid,s->fence.uuid,16);
    gzclose(b);if(!ok)return false;
    char tmp[PATH_MAX];
    if(snprintf(tmp,sizeof(tmp),"%s.XXXXXX",output)>=(int)sizeof(tmp))return false;
    int fd=mkstemp(tmp);if(fd<0)return false;
    gzFile g=gzdopen(fd,"wb1");if(!g){close(fd);unlink(tmp);return false;}
    h.version=3;h.count=s->count;h.used=s->used;h.timestamp=stamp;
    ok=gzwrite(g,&h,sizeof(h))==sizeof(h) && gzwrite(g,&s->baseline,8)==8 &&
        gzwrite(g,&s->fence,sizeof(s->fence))==sizeof(s->fence);
    for(uint32_t i=0;ok && i<s->count;){
        SegmentRef ref={s->origin[i],1};
        if(ref.first!=absent){
            while(i+ref.amount<s->count && s->origin[i+ref.amount]==ref.first+ref.amount)ref.amount++;
        }
        ok=gzwrite(g,&ref,sizeof(ref))==sizeof(ref);
        if(ok && ref.first==absent) {
            STNode *n=&s->nodes[i];
            uint32_t len=(i+1<s->count?s->nodes[i+1].offset:s->used)-n->offset;
            ok=gzwrite(g,n,sizeof(*n))==sizeof(*n) && gzwrite(g,&len,4)==4 && gzwrite(g,st_name(s,i),len)==(int)len;
        }
        i+=ref.amount;
    }
    if(gzclose(g)!=Z_OK)ok=false;
    if(ok && rename(tmp,output)==0)return true;
    unlink(tmp);return false;
}
// The baseline here is private to st_load_patch. Track the last consumer of
// each 128 KiB chunk before retiring it. Runs may be out of order or repeated.
// Include the following row because it supplies the end of the name string.
enum { RETIRE_CHUNK = 128 * 1024 };
static uint32_t *snapshot_last_uses(STIndex *old,STIndex *s){
    if(!old->mapped || RETIRE_CHUNK % getpagesize()) return NULL;
    size_t count=(old->count*sizeof(STNode)+RETIRE_CHUNK-1)/RETIRE_CHUNK;
    uint32_t *last=calloc(count,sizeof(*last));
    if(!last)return NULL;
    for(uint32_t i=0;i<s->count;i++){
        uint32_t k=s->origin[i];
        if(k==absent)continue;
        size_t lo=k*sizeof(STNode), hi=lo+sizeof(STNode)-1;
        if(k+1<old->count)hi+=sizeof(STNode);
        last[lo/RETIRE_CHUNK]=i+1;last[hi/RETIRE_CHUNK]=i+1;
    }
    return last;
}
static void retire_rows(STIndex *old,uint32_t *last,uint32_t k,uint32_t i){
    if(!last)return;
    size_t lo=k*sizeof(STNode),hi=lo+sizeof(STNode)-1;
    if(k+1<old->count)hi+=sizeof(STNode);
    for(size_t c=lo/RETIRE_CHUNK;c<=hi/RETIRE_CHUNK;c++){
        if(last[c]!=i+1 || (c+1)*RETIRE_CHUNK>old->count*sizeof(STNode))continue;
        // A failed hint only changes peak usage. The final munmap still owns the mapping.
        (void)madvise((char *)old->nodes+c*RETIRE_CHUNK,RETIRE_CHUNK,MADV_FREE_REUSABLE);
    }
}
STIndex *st_load_patch(const char *base,const char *input,const char *root,int64_t *stamp){
    uint32_t *last=NULL;
    int64_t ignored;
    STIndex *old=st_load(base,root,&ignored);
    if(!old)return NULL;
    STIndex *s=new_index();
    gzFile g=open_private(input);
    STHeader h;char extra;uint32_t stack[502];unsigned depth=0;
    if(!s || !g || gzread(g,&h,sizeof(h))!=sizeof(h) || h.magic!=0x54594459 ||
       h.version!=3 || h.stride!=sizeof(STNode) || h.count==0 || h.count>12000000 || h.used==0 ||
       h.used>1000000000 || h.device!=old->dev || h.inode!=old->nodes[0].ino ||
       h.timestamp<=0 || h.timestamp>time(NULL)+300 || strncmp(h.root,root,sizeof(h.root)) ||
       gzread(g,&s->baseline,8)!=8 || !s->baseline || s->baseline!=old->fence.id ||
       gzread(g,&s->fence,sizeof(s->fence))!=sizeof(s->fence) || memcmp(s->fence.uuid,old->fence.uuid,16))goto bad;
    s->count=h.count;s->dev=h.device;
    s->mapped=sizeof(STNode)*h.count>=8*1024*1024;s->space=h.used;
    s->nodes=snapshot_memory(sizeof(STNode)*h.count,s->mapped);
    s->origin=malloc(sizeof(uint32_t)*h.count);
    s->names=snapshot_memory(s->space,s->mapped);
    if(!s->nodes||!s->origin||!s->names)goto bad;
    // Copy names in contiguous runs. Leave reused node pages untouched until
    // we have released the old name pool. References may arrive out of order.
    for(uint32_t i=0;i<h.count;){
        SegmentRef ref;
        if(gzread(g,&ref,sizeof(ref))!=sizeof(ref)||!ref.amount||ref.amount>h.count-i)goto bad;
        uint32_t length;
        if(ref.first==absent){
            STNode *n=&s->nodes[i];
            if(ref.amount!=1 || gzread(g,n,sizeof(*n))!=sizeof(*n) || gzread(g,&length,4)!=4 ||
               !length || length>PATH_MAX || length>h.used-s->used ||
               gzread(g,s->names+s->used,length)!=(int)length)goto bad;
            if(s->names[s->used+length-1]!=0 || memchr(s->names+s->used,0,length-1))goto bad;
            n->offset=length; // temporary until the second pass
            s->origin[i]=absent;
        }else{
            if(ref.first>=old->count || ref.amount>old->count-ref.first)goto bad;
            uint32_t end=ref.first+ref.amount;
            uint32_t start=old->nodes[ref.first].offset;
            length=(end<old->count ? old->nodes[end].offset:old->used)-start;
            if(length>h.used-s->used)goto bad;
            memcpy(s->names+s->used,old->names+start,length);
            for(uint32_t j=0;j<ref.amount;j++)s->origin[i+j]=ref.first+j;
        }
        s->used+=length;
        i+=ref.amount;
    }
    if(s->used!=h.used || gzread(g,&extra,1)!=0 || !gzeof(g))goto bad;
    release_names(old);
    last=snapshot_last_uses(old,s);
    // Only the offsets and sizes are needed for the second pass. An inserted
    // name's length is bounded by the pool, never inferred from untrusted bytes.
    uint32_t offset=0;
    for(uint32_t i=0;i<h.count;i++){
        STNode *n=&s->nodes[i];
        uint32_t k=s->origin[i];
        if(k==absent){
            uint32_t length=n->offset;
            if(length>s->used-offset)goto bad;
            n->offset=offset;
            offset+=length;
        }else{
            *n=old->nodes[k];
            n->end=i+(n->end-k);
            uint32_t next=k+1<old->count?old->nodes[k+1].offset:old->used;
            uint32_t length=next-n->offset;
            retire_rows(old,last,k,i);
            if(length>s->used-offset)goto bad;
            n->offset=offset;
            offset+=length;
        }
        while(depth && s->nodes[stack[depth-1]].end==i)depth--;
        n->parent=depth?stack[depth-1]:0;
        if(n->flags&ST_DIR){if(depth>500)goto bad;stack[depth++]=i;}
    }
    if(offset!=h.used || s->nodes[0].ino!=h.inode || !validate_tree(s))goto bad;
    free(last);st_free(old);gzclose(g);*stamp=h.timestamp;return s;
bad:
    free(last);st_free(old);st_free(s);if(g)gzclose(g);return NULL;
}

void tidy_restore_rgba(void *pixels, uint32_t side) {
    if (!pixels || side == 0 || side > 4096 || (side & 3)) return;
    typedef uint8_t Block __attribute__((vector_size(16),aligned(1)));
    Block *image = pixels;
    const size_t columns = side / 4;
    for (size_t y = 1; y < side; ++y) {
        Block *current = image + y * columns;
        const Block *previous = current - columns;
        for (size_t x = 0; x < columns; ++x) current[x] ^= previous[x];
    }
}

#include <mach/mach.h>
#include <libproc.h>
#include <sys/sysctl.h>
#include <sys/resource.h>

bool tidy_memory(TidyMemory *out) {
    *out=(TidyMemory){0};
    vm_statistics64_data_t vm={0};
    mach_msg_type_number_t count=HOST_VM_INFO64_COUNT;
    mach_port_t host=mach_host_self();
    kern_return_t status=host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&vm,&count);
    mach_port_deallocate(mach_task_self(),host);
    if(status!=KERN_SUCCESS)return false;
    size_t bytes=sizeof(out->total);
    if(sysctlbyname("hw.memsize",&out->total,&bytes,NULL,0)||!out->total)return false;
    uint64_t page=vm_kernel_page_size;
    // Purgeable pages are reclaimable and must not count twice as app memory.
    out->app=(vm.internal_page_count>vm.purgeable_count ?
        vm.internal_page_count-vm.purgeable_count:0)*page;
    out->wired=vm.wire_count*page;
    out->compressed=vm.compressor_page_count*page;
    out->cached=((uint64_t)vm.external_page_count+vm.purgeable_count)*page;
    out->free_bytes=vm.free_count*page;
    bytes=sizeof(out->pressure);
    if(sysctlbyname("kern.memorystatus_vm_pressure_level",&out->pressure,&bytes,NULL,0))out->pressure=0;
    struct xsw_usage swap={0};
    bytes=sizeof(swap);
    if(!sysctlbyname("vm.swapusage",&swap,&bytes,NULL,0)){
        out->swap_used=swap.xsu_used; out->swap_total=swap.xsu_total; out->has_swap=true;
    }
    return true;
}
uint64_t tidy_footprint(int pid) {
    if(pid<=1)return 0;
    struct proc_bsdinfo b={0};
    if(proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&b,sizeof(b))!=sizeof(b) || b.pbi_uid!=getuid())return 0;
    struct rusage_info_v6 usage={0};
    if(proc_pid_rusage(pid,RUSAGE_INFO_V6,(rusage_info_t *)&usage))return 0;
    return usage.ri_phys_footprint;
}

// A PID alone can be recycled between a snapshot and confirmation.
uint64_t tidy_process_start(int pid) {
    if(pid<=1)return 0;
    struct proc_bsdinfo info={0};
    if(proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&info,sizeof(info))!=sizeof(info) ||
       info.pbi_uid!=getuid() || info.pbi_ruid!=getuid() || !info.pbi_start_tvsec)return 0;
    return (uint64_t)info.pbi_start_tvsec*1000000ULL+info.pbi_start_tvusec;
}
