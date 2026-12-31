#pragma once
#include <stdint.h>
#include <stdbool.h>
enum { ST_DIR=1, ST_FILE=2, ST_LINK=4, ST_CLOUD=8, ST_HARD=16, ST_PART=32, ST_MOUNT=64, ST_TRASH=128 };
enum { ST_CACHE=1, ST_TEMP, ST_LOG, ST_BUILD, ST_DEPS, ST_CODEX, ST_AI, ST_BIN, ST_APPS, ST_SUPPORT, ST_DEV, ST_LIB, ST_MEDIA, ST_ARCHIVE, ST_MISC };
typedef struct {
    int64_t bytes, logical, modified;
    uint64_t ino;
    uint32_t parent, end, offset, uid;
    uint16_t issue;
    uint8_t flags, kind, project, unreadable;
} STNode;
typedef struct STIndex STIndex;
typedef bool (*STProgress)(void *, uint32_t, const char *);
STIndex *st_scan(const char *path, STProgress progress, void *ctx);
const STNode *st_nodes(STIndex *);
const char *st_name(STIndex *, uint32_t);
uint32_t st_count(STIndex *);
void st_free(STIndex *);
bool st_matches(STIndex *, uint32_t, const char *);

// Internal, versioned metadata-only snapshot. The reader verifies the root identity.
bool st_save(STIndex *,const char *file,const char *root,int64_t timestamp);
STIndex *st_load(const char *file,const char *root,int64_t *timestamp);

typedef struct {uint64_t id; uint8_t uuid[16];} STFence;
typedef struct {uint32_t visited,reused,directories,events; int32_t status;} STUpdate;
typedef bool (*STChange)(void *,const char *,bool,bool);
enum {ST_UNAVAILABLE=1, ST_RESET, ST_GAP, ST_OVERFLOW, ST_TIMEOUT, ST_NOBASE, ST_IDENTITY, ST_INTERRUPTED, ST_INCOMPLETE};
bool st_fence(const char *root,STFence *fence);
int st_changes(const char *root,const STFence *prior,STFence *next,STChange handler,void *ctx);
// Consumes the caller's exclusive raw snapshot, including on failure.
STIndex *st_consume_snapshot(STIndex *,const char *,STProgress,void *,STUpdate *,bool *);
STIndex *st_refresh(STIndex *old,const char *path,STProgress callback,void *context,STUpdate *stats);
STIndex *st_recheck(STIndex *,const char *,STProgress,void *,STUpdate *,const uint32_t *,uint32_t);
bool st_tracked(STIndex *s);
bool st_save_patch(STIndex *,const char *base,const char *output,const char *root,int64_t stamp);
STIndex *st_load_patch(const char *base,const char *input,const char *root,int64_t *stamp);

// Restore XOR-predicted rows of a tightly packed RGBA8 Metal texture.
void tidy_restore_rgba(void *pixels, uint32_t side);

// These are runtime properties. No change to the on-disk STNode stride.
bool st_is_virtual(const STIndex *,const char *);
uint32_t st_retries(const STIndex *);
uint32_t st_recovered(const STIndex *);
#ifdef ST_TEST
void st_test_open_error(const char *,int,int);
#endif

// System totals only. No task ports, process arguments or application documents.
typedef struct {
    uint64_t total, app, wired, compressed, cached, free_bytes, swap_used, swap_total;
    int pressure;
    bool has_swap;
} TidyMemory;
bool tidy_memory(TidyMemory *);
uint64_t tidy_footprint(int pid);

uint64_t tidy_process_start(int pid);
