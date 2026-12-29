// Read only. Compare restored metadata without printing any filenames.
#include "Engine.h"
#include "Metrics.h"
#include <time.h>
#include <stdio.h>
#include <string.h>
#include <zlib.h>
#include <assert.h>

int main(int argc,char **argv) {
    if(argc!=4)return 1;
    int64_t stamp;
    double start=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9;
    ProfileSample a=tidy_sample(0);
    STIndex *s=st_load_patch(argv[1],argv[2],argv[3],&stamp);
    assert(s);
    ProfileSample b=tidy_sample(0);
    double t=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9-start;
    const STNode *n=st_nodes(s);
    uint32_t count=st_count(s);
    uLong rows=crc32(0,(const Bytef*)n,count*sizeof(*n));
    size_t bytes=n[count-1].offset+strlen(st_name(s,count-1))+1;
    uLong names=crc32(0,(const Bytef*)st_name(s,0),(uInt)bytes);
    printf("%.3f,%.2f,%.2f,%.2f,%.2f,%u,%lld,%lld,%lx,%lx\n",t,b.cpuMS-a.cpuMS,b.energyMJ-a.energyMJ,
        b.footprintMiB,b.peakMiB,count,n[0].bytes,stamp,rows,names);
    st_free(s);
}
