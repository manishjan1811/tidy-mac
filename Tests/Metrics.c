#include "Metrics.h"
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/resource.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>

ProfileSample tidy_sample(int pid) {
    struct rusage_info_v6 u={0};
    if (!pid) pid=getpid();
    if(proc_pid_rusage(pid,RUSAGE_INFO_V6,(rusage_info_t *)&u)!=0) {
        perror("proc_pid_rusage");exit(2);
    }
    mach_timebase_info_data_t scale;
    mach_timebase_info(&scale);
    double ms=(u.ri_user_time+u.ri_system_time)*(double)scale.numer/scale.denom/1000000.;
    task_power_info_v2_data_t p={0};
    mach_msg_type_number_t count=TASK_POWER_INFO_V2_COUNT;
    int ok=pid==getpid() && task_info(mach_task_self(),TASK_POWER_INFO_V2,(task_info_t)&p,&count)==KERN_SUCCESS;
    return (ProfileSample){ms,u.ri_phys_footprint/1048576.,u.ri_lifetime_max_phys_footprint/1048576.,
        u.ri_resident_size/1048576.,u.ri_energy_nj/1e6,u.ri_interrupt_wkups,p.gpu_energy.task_gpu_utilisation,ok};
}

#ifdef TIDY_OBSERVE
#include <string.h>
#include <time.h>
int main(int argc,char **argv) {
    if(argc!=3) return 1;
    int pid=atoi(argv[1]);
    char path[PROC_PIDPATHINFO_MAXSIZE]={0};
    const char *suffix="/Tidy.app/Contents/MacOS/Tidy";
    if(pid<=0 || proc_pidpath(pid,path,sizeof path)<=0 || strlen(path)<strlen(suffix) ||
       strcmp(path+strlen(path)-strlen(suffix),suffix)) return 2;
    double t=clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9;
    ProfileSample a=tidy_sample(pid);
    for(int i=0;i<atoi(argv[2]);i++) {
        sleep(1);
        ProfileSample b=tidy_sample(pid);
        printf("%.3f,%.3f,%.3f,%.3f,%.3f,%.4f,%llu\n",clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9-t,
            b.cpuMS-a.cpuMS,b.footprintMiB,b.peakMiB,b.rssMiB,b.energyMJ-a.energyMJ,b.wakeups-a.wakeups);
        fflush(stdout);
    }
}
#endif
