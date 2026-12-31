#include "Engine.h"
#include <stdio.h>
// Replay repeated invalidations of missing/dropped names. No real files are modified.
int st_changes(const char *root,const STFence *prior,STFence *next,STChange handler,void *ctx){
    (void)root;
    *next=*prior;
    for (int i=0;i<8192;i++){
        char path[128];
        snprintf(path,sizeof path,"Applications/.Tidy-Replay-Dropped-76-%d",i%64);
        if(!handler(ctx,path,false,false))return ST_INTERRUPTED;
    }
    return 0;
}
