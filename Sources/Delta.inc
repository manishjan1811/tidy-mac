// Included by Engine.c, sharing its metadata parser and file classification.
enum { CHILD_DIRTY=1, LIST_DIRTY=2, TREE_DIRTY=4, REUSED=8, MAP_BUILT=16, ROW_DIRTY=32, MARKER_CHANGED=64 };
typedef struct Added {
    struct Added *next;
    uint32_t parent;
    char name[];
} Added;
typedef struct {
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
static void reuse_branch(STIndex *s,uint32_t old,uint32_t parent){
    Delta *d=s->delta;
    STIndex *base=d->old;
    const STNode *n=&base->nodes[old];
    const uint32_t count=n->end-old;
    uint32_t length=(n->end<base->count?base->nodes[n->end].offset:base->used)-n->offset;
    if(!reserve(s,s->count+count,s->used+length)){s->stop=true;return;}
    memcpy(s->names+s->used,base->names+n->offset,length);
    uint32_t shift=s->count-old,offset=s->used-n->offset;
    for(uint32_t j=old;j<n->end;j++){
        STNode v=base->nodes[j];
        v.parent=(j==old)?parent:v.parent+shift;
        v.end+=shift;v.offset+=offset;
        s->origin[s->count]=base->origin?base->origin[j]:j;
        s->nodes[s->count++]=v;
    }
    memset(d->marks+old,REUSED,count);
    s->used+=length;
    d->stats->reused+=count;
    s->nodes[parent].bytes+=n->bytes;s->nodes[parent].logical+=n->logical;
    s->nodes[parent].unreadable|=n->unreadable;s->nodes[parent].flags|=n->flags&ST_PART;
}
