#include "../Sources/Engine.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static bool status(void *c,uint32_t n,const char *p){if(n%262144==0)fprintf(stderr,"%u entries\n",n);return true;}
int main(int argc,char **argv){
    STIndex *s=st_scan(argv[1],status,NULL); if(!s)return 1;
    const STNode *nodes=st_nodes(s);
    unsigned failed=0, cloud=0;
    int64_t totals[16]={0};
    for(uint32_t i=0;i<st_count(s);i++){
        STNode n=nodes[i];
        if(n.issue)failed++;
        if(n.flags&ST_CLOUD)cloud++;
        if(n.flags&ST_FILE)totals[n.kind]+=n.bytes;
        if(!n.parent || (n.flags&ST_DIR && (!strcmp(st_name(s,n.parent),"Users") || (nodes[n.parent].parent && !strcmp(st_name(s,nodes[n.parent].parent),"Users")) || !strcmp(st_name(s,n.parent),".codex")) && n.bytes>100000000))
        printf("%12lld %12lld %8u %d %d %s/%s\n",n.bytes,n.logical,n.end-i,n.issue,n.flags,st_name(s,n.parent),st_name(s,i));
    }
    for(unsigned k=1;k<=15;k++)printf("%2u %lld\n",k,totals[k]);
    printf("issues %u, cloud %u\n",failed,cloud);
    st_free(s);
}
