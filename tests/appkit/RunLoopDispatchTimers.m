#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <mach/mach_time.h>
#import <stdio.h>
#import <dispatch/dispatch.h>
#import <stdlib.h>
static int callbacks;
static void source(void *p) { callbacks++; }
static void timer(CFRunLoopTimerRef t, void *p) { callbacks++; if (p) CFRunLoopStop(CFRunLoopGetCurrent()); }
static double now(void) { mach_timebase_info_data_t tb; mach_timebase_info(&tb); return (double)mach_absolute_time()*tb.numer/tb.denom*1e-9; }
static void check(const char *label,double seconds,int expected) { printf("%s seconds=%.6f callbacks=%d\n",label,seconds,callbacks); if (seconds<0 || seconds>.3 || callbacks!=expected) abort(); }
@interface Target:NSObject
-(void)fire:(NSTimer *)t;
@end
@implementation Target
-(void)fire:(NSTimer *)t { callbacks++; }
@end
int main(void) { @autoreleasepool {
 setbuf(stdout,NULL); puts("APP ENTER"); [NSApplication sharedApplication]; puts("APP EXIT");
 CFRunLoopSourceContext sc={0};sc.perform=source;
 CFRunLoopSourceRef s=CFRunLoopSourceCreate(NULL,0,&sc);CFRunLoopAddSource(CFRunLoopGetCurrent(),s,kCFRunLoopDefaultMode);
 double start=now(); [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];check("NS DEADLINE",now()-start,0);
 for (int iteration=0;iteration<6;iteration++) {
  callbacks=0;
  CFRunLoopTimerContext tc={0};tc.info=iteration==3||iteration==4?(void*)1:NULL;
  CFRunLoopTimerRef t=CFRunLoopTimerCreate(NULL,CFAbsoluteTimeGetCurrent()+.01,0,0,0,timer,&tc);
  if(iteration==0||iteration==2||iteration==3||iteration==4||iteration==5) CFRunLoopAddTimer(CFRunLoopGetCurrent(),t,kCFRunLoopDefaultMode);
  if(iteration==5) CFRunLoopTimerInvalidate(t);
  if(iteration==1) CFRunLoopSourceSignal(s);
  callbacks=0;start=now();
  CFRunLoopRunInMode(kCFRunLoopDefaultMode,iteration==3?1e30:iteration==4?INFINITY:.03,false);
  check(iteration==0?"CF TIMER":iteration==1?"POSTED SOURCE":iteration==2?"CF TIMER REPEAT":iteration==3?"HUGE STOP":iteration==4?"INFINITE STOP":"CANCEL TIMER",now()-start,iteration==5?0:1);
  CFRelease(t);
 }
 callbacks=0;Target *target=[Target new];[NSTimer scheduledTimerWithTimeInterval:.01 target:target selector:@selector(fire:) userInfo:nil repeats:NO];start=now();[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];check("NS TIMER",now()-start,1);[target release];
 callbacks=0;dispatch_async(dispatch_get_main_queue(),^{callbacks++;});start=now();CFRunLoopRunInMode(kCFRunLoopDefaultMode,.03,false);check("DISPATCH MAIN",now()-start,1);
 // Dispatch deadlines permit late delivery. Stop on delivery instead of
 // assuming the callback will run within one 30 ms observation window.
 callbacks=0;
 start=now();
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,10000000),dispatch_get_main_queue(),^{
  callbacks++;
  CFRunLoopStop(CFRunLoopGetCurrent());
 });
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,1,false);
 double elapsed=now()-start;
 check("DISPATCH TIMER",elapsed,1);
 if(elapsed<.01) abort();
 CFRunLoopRemoveSource(CFRunLoopGetCurrent(),s,kCFRunLoopDefaultMode);CFRelease(s);
 puts("PASS DEADLINE SUITE");
 }return 0;}
