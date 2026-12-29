#include <stdint.h>
typedef struct {
    double cpuMS, footprintMiB, peakMiB, rssMiB, energyMJ;
    uint64_t wakeups, gpuTicks;
    int gpuValid;
} ProfileSample;
ProfileSample tidy_sample(int pid);
