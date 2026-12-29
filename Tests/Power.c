// Standalone device context logger. Do not attribute these readings to one app.
#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>
#include <time.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
static int64_t number(CFTypeRef v){
    int64_t n=-1;
    if(v && CFGetTypeID(v)==CFNumberGetTypeID())CFNumberGetValue(v,kCFNumberSInt64Type,&n);
    return n;
}
static int64_t reading(io_service_t o,CFStringRef key){
    if(!o)return -1;
    CFTypeRef v=IORegistryEntryCreateCFProperty(o,key,NULL,0);
    int64_t n=number(v);
    if(v && CFGetTypeID(v)==CFBooleanGetTypeID())n=CFBooleanGetValue(v);
    if(v)CFRelease(v);
    return n;
}
int main(int argc,char **argv){
    io_service_t b=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AppleSmartBattery"));
    io_service_t gpu=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOAccelerator"));
    puts("epoch,external,charging,percent,mV,mA,deviceGPUPercent");
    for(int i=0;i<(argc>1?atoi(argv[1]):1);i++){
        CFDictionaryRef d=gpu?IORegistryEntryCreateCFProperty(gpu,CFSTR("PerformanceStatistics"),NULL,0):NULL;
        int64_t util=d && CFGetTypeID(d)==CFDictionaryGetTypeID()?number(CFDictionaryGetValue(d,CFSTR("Device Utilization %"))):-1;
        if(d)CFRelease(d);
        printf("%ld,%lld,%lld,%lld,%lld,%lld,%lld\n",time(NULL),reading(b,CFSTR("ExternalConnected")),
            reading(b,CFSTR("IsCharging")),reading(b,CFSTR("CurrentCapacity")),reading(b,CFSTR("Voltage")),reading(b,CFSTR("InstantAmperage")),util);
        fflush(stdout);
        if(argc>1 && i+1<atoi(argv[1]))sleep(2);
    }
    if(b)IOObjectRelease(b);
    if(gpu)IOObjectRelease(gpu);
}
