// Test-only journal for a generated file tree. Run via dense-check.sh in a private scratch folder.
#include "Engine.h"
#include "Metrics.h"
#include <assert.h>
#include <fcntl.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <zlib.h>
enum { groups=168, width=1024, changed=24 };
int st_changes(const char *root,const STFence *prior,STFence *next,STChange handler,void *ctx){
    *next=*prior;
    for(int i=0;i<changed;i++)for(int j=0;j<width;j++){
        char file[128];
        snprintf(file,sizeof file,"group%d/sample%d.dat",i,j);
        if(!handler(ctx,file,false,false))return ST_INTERRUPTED;
    }
    return 0;
}
static bool cancelCopy(void *ctx,uint32_t n,const char *label){
    return strcmp(label,"Reusing unchanged folders")!=0;
}
static void create(void){
    assert(mkdir("tree",0700)==0);
    for(int i=0;i<groups;i++){
        char dir[64];snprintf(dir,sizeof dir,"tree/group%d",i);
        assert(!mkdir(dir,0700));
        int fd=open(dir,O_RDONLY|O_DIRECTORY);assert(fd>=0);
        for(int j=0;j<width;j++){
            char file[64];snprintf(file,sizeof file,"sample%d.dat",j);
            int f=openat(fd,file,O_CREAT|O_EXCL|O_WRONLY,0600);
            assert(f>=0);close(f);
        }
        close(fd);
    }
}
int main(int argc,char**argv){
    assert(argc==2);
    if(!strcmp(argv[1],"prepare"))create();
    char *root=realpath("tree",NULL);assert(root);
    if(!strcmp(argv[1],"prepare")){
        STIndex *a=st_scan(root,NULL,NULL);
        assert(a && st_tracked(a) && st_save(a,"dense.gz",root,time(NULL)));st_free(a);
        for(int i=0;i<changed;i++)for(int j=0;j<width;j++){
            char file[128];snprintf(file,sizeof file,"tree/group%d/sample%d.dat",i,j);
            if(j%31==0)assert(!unlink(file));else assert(!truncate(file,1024+j));
        }
        free(root);return 0;
    }
    int64_t stamp;
    STIndex *out=NULL;
    STUpdate stats={0};
    double start=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9;
    ProfileSample a=tidy_sample(0);
    if(!strcmp(argv[1],"full"))out=st_scan(root,NULL,NULL);
    else {
        STIndex *base=st_load("dense.gz",root,&stamp);assert(base);
#ifdef BASELINE75
        out=st_refresh(base,root,NULL,NULL,&stats);
        st_free(base);
#else
        bool unchanged=false;
        bool cancel=!strcmp(argv[1],"cancel");
        out=st_consume_snapshot(base,root,cancel?cancelCopy:NULL,NULL,&stats,&unchanged);
        if(cancel){assert(!out && stats.status==ST_INTERRUPTED);free(root);return 0;}
        assert(!unchanged);
#endif
    }
    assert(out);
    ProfileSample b=tidy_sample(0);
    double seconds=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9-start;
    uint32_t count=st_count(out);
    const STNode *nodes=st_nodes(out);
    size_t bytes=nodes[count-1].offset+strlen(st_name(out,count-1))+1;
    printf("%.5f,%.3f,%.2f,%.2f,%u,%lld,%lld,%lu,%lu\n",seconds,b.cpuMS-a.cpuMS,b.peakMiB,b.energyMJ-a.energyMJ,count,nodes[0].bytes,nodes[0].logical,
        crc32(0,(const Bytef*)nodes,count*sizeof(*nodes)),crc32(0,(const Bytef*)st_name(out,0),bytes));
    st_free(out);free(root);
    return 0;
}
