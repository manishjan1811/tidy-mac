// Included by Engine.c, sharing its metadata parser and file classification.
enum { CHILD_DIRTY=1, LIST_DIRTY=2, TREE_DIRTY=4, REUSED=8, MAP_BUILT=16, ROW_DIRTY=32, MARKER_CHANGED=64 };
typedef struct Added {
    struct Added *next;
    uint32_t parent;
    char name[];
} Added;
// A scheduled disk-backed refresh has a private input. Defer large
// unchanged subtrees until the last old-index lookup has finished.
typedef struct {
    uint32_t first, dest, count, name, destName, length, parent;
} ReuseRun;
typedef struct {
    ReuseRun *runs;
    uint32_t runCount,runCap;
    Added **added;
    STIndex *old;
    STUpdate *stats;
    uint8_t *marks;
    // Directory lookup keyed by parent index and child name, populated lazily.
    uint32_t *slots;
    size_t limit,size;
    uint32_t parent;
    STProgress progress;
    void *ctx;
} Delta;
static const uint32_t absent=UINT32_MAX;
static size_t child_hash(uint32_t parent,const char *name){
    size_t h=(size_t)parent+1469598103934665603ULL;
    for(const unsigned char *p=(const unsigned char*)name;*p;p++)h=(h^*p)*1099511628211ULL;
    return h;
}
static void map_add(Delta *d,uint32_t i){
    size_t slot=child_hash(d->old->nodes[i].parent,st_name(d->old,i))&(d->limit-1);
    while(d->slots[slot])slot=(slot+1)&(d->limit-1);
    d->slots[slot]=i;d->size++;
}
static bool prepare_map(Delta *d,uint32_t parent){
    if(d->marks[parent]&MAP_BUILT)return true;
    STNode *nodes=d->old->nodes;
    for(uint32_t j=parent+1;j<nodes[parent].end;j=nodes[j].end){

        if(d->size*2>=d->limit){
            size_t old=d->limit,cap=old?old*2:1024;
            uint32_t *entries=calloc(cap,sizeof(uint32_t));
            if(!entries)return false;
            uint32_t *prev=d->slots;d->slots=entries;d->limit=cap;d->size=0;
            for(size_t k=0;k<old;k++)if(prev[k])map_add(d,prev[k]);
            free(prev);
        }
        map_add(d,j);
    }
    d->marks[parent]|=MAP_BUILT;
    return true;
}
static uint32_t lookup(Delta *d,uint32_t parent,const char *name){
    if(parent==absent || !d->limit)return absent;
    size_t slot=child_hash(parent,name)&(d->limit-1);
    while(d->slots[slot]){
        uint32_t j=d->slots[slot];
        if(d->old->nodes[j].parent==parent && !strcmp(name,st_name(d->old,j)))return j;
        slot=(slot+1)&(d->limit-1);
    }
    return absent;
}
static bool add_name(Delta *d,uint32_t parent,const char *part){
    size_t bucket=parent%4096;
    if(d->marks[parent]&LIST_DIRTY)return true;
    unsigned count=0;
    for(Added *e=d->added[bucket];e;e=e->next){
        if(parent!=e->parent)continue;
        if(!strcmp(part,e->name))return true;
        if(++count>=128){d->marks[parent]|=LIST_DIRTY;return true;}
    }
    // Fall back to one bulk directory read for bursts of new names. Bound
    // per-parent insertion work even for a large package installation.
    Added *e=malloc(sizeof(*e)+strlen(part)+1);
    if(!e)return false;
    e->parent=parent;strcpy(e->name,part);
    e->next=d->added[bucket];d->added[bucket]=e;
    d->marks[parent]|=CHILD_DIRTY;
    return true;
}
static bool mark_event(void *ctx,const char *input,bool deep,bool directory){
    Delta *d=ctx;
    if(d->stats->events%2048==0 && d->progress && !d->progress(d->ctx,0,"Reading change history")){
        d->stats->status=ST_INTERRUPTED;return false;
    }
    d->stats->events++;
    uint32_t parent=0;
    char buf[PATH_MAX];if(strlcpy(buf,input,sizeof(buf))>=sizeof(buf))return false;
    char *p=buf,*part;
    while((part=strsep(&p,"/"))!=NULL){
        if(!*part)continue;
        if(!strcmp(part,".")||!strcmp(part,".."))return false;
        if(!prepare_map(d,parent))return false;
        uint32_t child=lookup(d,parent,part);
        if(child==absent)return add_name(d,parent,part);
        if(d->old->nodes[child].flags&ST_MOUNT)return true;
        if(!p || !(d->old->nodes[child].flags&ST_DIR)){
            d->marks[parent]|=CHILD_DIRTY;
            if(d->old->nodes[parent].project && (!strcmp(part,".git") || suffix(part,".json") ||
               suffix(part,".toml") || suffix(part,".mod") || suffix(part,".swift") ||
               suffix(part,".txt") || suffix(part,".yaml") || suffix(part,".gradle") ||
               suffix(part,".xcodeproj") || d->old->nodes[parent].project==2))
                d->marks[parent]|=MARKER_CHANGED;
            d->marks[child]|=deep?TREE_DIRTY:directory?LIST_DIRTY:ROW_DIRTY;
            return true;
        }
        d->marks[parent]|=CHILD_DIRTY;
        parent=child;
    }
    d->marks[parent]|=LIST_DIRTY;
    return true;
}
static bool reserve(STIndex *s,uint32_t count,uint32_t names){
    if(count>12000000 || names>1000000000)return false;
    if(s->capacity<count){
        uint32_t cap=count+65536;
        STNode *n=realloc(s->nodes,(size_t)cap*sizeof(STNode));if(!n)return false;
        s->nodes=n;
        if(s->delta || s->origin){
            uint32_t *orig=realloc(s->origin,(size_t)cap*sizeof(uint32_t));if(!orig)return false;
            s->origin=orig;
        }
        s->capacity=cap;
    }
    if(s->space<names){
        uint32_t cap=names+2097152;
        char *p=realloc(s->names,cap);if(!p)return false;
        s->names=p;s->space=cap;
    }
    return true;
}
static void copy_run(STIndex *s,const STIndex *old,ReuseRun r){
    STNode *dst=s->nodes+r.dest;
    const STNode *src=old->nodes+r.first;
    uint32_t shift=r.dest-r.first,offset=r.destName-r.name;
    memcpy(s->names+r.destName,old->names+r.name,r.length);
    if(!shift && !offset)memcpy(dst,src,r.count*sizeof(*src));
    else for(uint32_t j=0;j<r.count;j++){
        STNode v=src[j];
        v.parent+=shift;v.end+=shift;v.offset+=offset;
        dst[j]=v;
    }
    dst[0].parent=r.parent;
    if(old->origin)memcpy(s->origin+r.dest,old->origin+r.first,r.count*sizeof(uint32_t));
    else for(uint32_t j=0;j<r.count;j++)s->origin[r.dest+j]=r.first+j;
}

enum { MERGE_BLOCK=128*1024 };
static bool plan_run(Delta *d,ReuseRun run) {
    if(d->runCount==d->runCap){
        uint32_t cap=d->runCap ? d->runCap*2 : 256;
        ReuseRun *items=realloc(d->runs,cap*sizeof(*items));
        if(!items)return false;
        d->runs=items;d->runCap=cap;
    }
    d->runs[d->runCount++]=run;
    return true;
}
// Only whole pages of private, anonymous mappings can be retired. Count
// readers per block so reordered and overlapping ranges are both safe.
static void account_blocks(void *start,size_t capacity,uint32_t *readers,
                           size_t at,size_t bytes,bool copyFinished){
    if(!readers || !bytes)return;
    for(size_t i=at/MERGE_BLOCK;i<=(at+bytes-1)/MERGE_BLOCK;i++){
        if(!copyFinished){readers[i]++;continue;}
        if(--readers[i]==0 && (i+1)*MERGE_BLOCK<=capacity)
            (void)madvise((char*)start+i*MERGE_BLOCK,MERGE_BLOCK,MADV_FREE_REUSABLE);
    }
}
static bool materialize(STIndex *s,Delta *d){
    if(!d->runCount)return true;
    STIndex *old=d->old;
    const size_t nodes=(size_t)old->count*sizeof(STNode),names=old->used;
    uint32_t *nr=calloc((nodes+MERGE_BLOCK-1)/MERGE_BLOCK,sizeof(*nr));
    uint32_t *sr=calloc((names+MERGE_BLOCK-1)/MERGE_BLOCK,sizeof(*sr));
    bool ok=true;
    for(unsigned pass=0;pass<2 && ok;pass++){
        for(uint32_t i=0;i<d->runCount;i++){
            ReuseRun r=d->runs[i];
            if(pass){
                if(i%256==0 && d->progress && !d->progress(d->ctx,d->stats->visited,"Reusing unchanged folders")){
                    d->stats->status=ST_INTERRUPTED;ok=false;break;
                }
                copy_run(s,old,r);
            }
            account_blocks(old->nodes,nodes,nr,r.first*sizeof(STNode),r.count*sizeof(STNode),pass);
            account_blocks(old->names,names,sr,r.name,r.length,pass);
        }
    }
    free(nr);free(sr);
    return ok;
}
static void reuse_branch(STIndex *s,uint32_t old,uint32_t parent){
    Delta *d=s->delta;
    STIndex *base=d->old;
    const STNode *n=&base->nodes[old];
    const uint32_t count=n->end-old;
    uint32_t length=(n->end<base->count?base->nodes[n->end].offset:base->used)-n->offset;
    if(!reserve(s,s->count+count,s->used+length)){s->stop=true;return;}
    ReuseRun run={old,s->count,count,n->offset,s->used,length,parent};
    if(base->privateMerge && base->mapped && count>=64 && MERGE_BLOCK%getpagesize()==0){
        // Bound the overlap even when a single unchanged subtree is huge.
        for(uint32_t j=old;j<n->end;){
            uint32_t limit=n->end-j>4096 ? j+4096:n->end;
            uint32_t offset=base->nodes[j].offset;
            uint32_t end=limit<base->count ? base->nodes[limit].offset:base->used;
            ReuseRun part={j,s->count+(j-old),limit-j,offset,s->used+(offset-n->offset),
                           end-offset,j==old?parent:base->nodes[j].parent+(s->count-old)};
            if(!plan_run(d,part)){s->stop=true;return;}
            j=limit;
        }
    }else copy_run(s,base,run);
    s->count+=count;
    memset(d->marks+old,REUSED,count);
    s->used+=length;
    d->stats->reused+=count;
    s->nodes[parent].bytes+=n->bytes;s->nodes[parent].logical+=n->logical;
    s->nodes[parent].unreadable|=n->unreadable;s->nodes[parent].flags|=n->flags&ST_PART;
}
