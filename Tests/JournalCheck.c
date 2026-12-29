// Compile separately with ST_TEST for deterministic cases. --live also tests the real journal.
#include "Engine.h"
#include <string.h>
#include <unistd.h>
#include <stdlib.h>
#include <fcntl.h>
#include <assert.h>
#include <stdio.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <limits.h>
#include <CoreServices/CoreServices.h>
extern STIndex *st_test_merge(STIndex*,const char*,STProgress,void*,STUpdate*,const char*,size_t);
static char root[PATH_MAX];
static bool cancel(void *ctx,uint32_t i,const char *p){return false;}
static void write_sample(const char *name,int n){
    int fd=open(name,O_WRONLY|O_CREAT|O_TRUNC,0600);
    assert(fd>=0);
    for(int i=0;i<n;i++){char b[4096];memset(b,'a',sizeof b);assert(write(fd,b,sizeof b)==sizeof b);}
    close(fd);
}
static void compare(STIndex*a,STIndex*b,uint32_t i,uint32_t j){
    const STNode *x=st_nodes(a),*y=st_nodes(b);
    if(strcmp(st_name(a,i),st_name(b,j))||x[i].bytes!=y[j].bytes||x[i].logical!=y[j].logical||x[i].ino!=y[j].ino||
       x[i].flags!=y[j].flags||x[i].kind!=y[j].kind||x[i].project!=y[j].project||x[i].modified!=y[j].modified||
       x[i].issue!=y[j].issue||x[i].uid!=y[j].uid||x[i].end-i!=y[j].end-j){
        printf("Mismatch %s %s: %lld vs %lld bytes, logical %lld vs %lld flags %d %d, children %u %u\n",
            st_name(a,i),st_name(b,j),x[i].bytes,y[j].bytes,x[i].logical,y[j].logical,x[i].flags,y[j].flags,x[i].end-i,y[j].end-j);abort();
    }
    for(uint32_t k=i+1;k<x[i].end;k=x[k].end){
        uint32_t m=j+1;
        while(m<y[j].end && strcmp(st_name(a,k),st_name(b,m)))m=y[m].end;
        assert(m<y[j].end);compare(a,b,k,m);
    }
}
int main(int argc,char**argv){
    setbuf(stdout,NULL);
    int live=argc>1 && !strcmp(argv[1],"--live");
    assert(getcwd(root,sizeof root));
    assert(!mkdir("scope",0700));assert(!chdir("scope"));assert(getcwd(root,sizeof root));
    printf("Journal scope: %s\n",root);
    mkdir("unchanged",0700);mkdir("edited",0700);mkdir("left",0700);mkdir("right",0700);
    mkdir("edited/static",0700);
    for(int i=0;i<100;i++){
        char name[100];snprintf(name,100,"unchanged/%d",i);write_sample(name,1);
        snprintf(name,100,"edited/static/%d",i);write_sample(name,1);
    }
    write_sample("edited/b",1);write_sample("edited/old",2);write_sample("left/hard",1);link("left/hard","right/hard");
    write_sample("right/single",1);mkdir("left/old",0700);write_sample("left/old/item",3);
    if(live)usleep(650000);
    STIndex*base=st_scan(root,NULL,NULL);assert(base);
    printf("Checkpoint available: %d\n",st_tracked(base));
    assert(st_save(base,"../test.gz",root,time(NULL)));st_free(base);
    int64_t t; base=st_load("../test.gz",root,&t);assert(base);
    if(live)assert(st_tracked(base));
    write_sample("edited/b",6);unlink("edited/old");mkdir("edited/new",0700);write_sample("edited/new/c",4);
    symlink("/private/tmp","edited/ignore");write_sample("edited/package.json",1);
    unlink("left/hard");link("right/single","left/newhard");
    rename("left/old","edited/renamed");
    char changes[]="edited/package.json\0edited/b\0edited/old\0edited/new/c\0edited/ignore\0left/hard\0left/old\0edited/renamed\0left/newhard";
    if(live)usleep(800000);
    STUpdate stats;
    STIndex *result=live?st_refresh(base,root,NULL,NULL,&stats):st_test_merge(base,root,NULL,NULL,&stats,changes,sizeof changes);
    printf("Update: status=%d, events=%d, visited=%d, reused=%d, listed=%d\n",stats.status,stats.events,stats.visited,stats.reused,stats.directories);
    assert(result && stats.reused>=200);
    STIndex *full=st_scan(root,NULL,NULL);assert(full);compare(result,full,0,0);
    if(live){
        assert(st_save_patch(result,"../test.gz","../delta.gz",root,time(NULL)));
        STIndex *saved=st_load_patch("../test.gz","../delta.gz",root,&t);
        assert(saved);compare(saved,full,0,0);
        st_free(result);result=saved;
    }
    st_free(full);
    assert(!st_test_merge(base,root,cancel,NULL,&stats,changes,sizeof changes));
    assert(stats.status==ST_INTERRUPTED);
    assert(st_nodes(base)[0].bytes!=st_nodes(result)[0].bytes);
    st_free(base);
    // No changes must leave the entire tree reusable.
    if(live)usleep(350000);
    STIndex *same=live?st_refresh(result,root,NULL,NULL,&stats):st_test_merge(result,root,NULL,NULL,&stats,"",0);
    printf("No changes: events=%d, visited=%u, reused=%u, status=%d\n",stats.events,stats.visited,stats.reused,stats.status);
    assert(!same && !stats.status && stats.visited==0 && stats.reused==st_count(result));
    write_sample("edited/static/2",6);unlink("edited/package.json");
    if(live)usleep(650000);
    char events[]="edited/static/2\0edited/package.json";
    STIndex *second=live?st_refresh(result,root,NULL,NULL,&stats):st_test_merge(result,root,NULL,NULL,&stats,events,sizeof events);
    assert(second);full=st_scan(root,NULL,NULL);
    compare(second,full,0,0);
    if(live){
        assert(st_save_patch(second,"../test.gz","../delta.gz",root,time(NULL)));
        STIndex *saved=st_load_patch("../test.gz","../delta.gz",root,&t);
        assert(saved);compare(saved,full,0,0);st_free(saved);
        assert(truncate("../delta.gz",65)==0);
        assert(!st_load_patch("../test.gz","../delta.gz",root,&t));
        puts("PASS • two cumulative updates across restart, damaged patch rejected");
    }
    st_free(second);st_free(full);st_free(result);
    printf("PASS • contents, add, rename, removal, new subtree, hard links, no changes, cancellation, exact metadata and totals\n");
}
