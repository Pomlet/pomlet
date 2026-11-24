#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <sys/resource.h>
#import <dispatch/dispatch.h>

static dispatch_semaphore_t workerReturned;

@interface NSApplication (ModalOracleDelivery)
- (void)_stopModalSessionWithCode:(NSArray *)request;
@end

@interface ModalOracleApplication : NSApplication {
    NSUInteger _passes;
    BOOL _eventStop;
    BOOL _boundaryStop;
    NSUInteger _deliveredStops;
}
@property NSUInteger passes;
@property BOOL eventStop;
@property BOOL boundaryStop;
@property(readonly) NSUInteger deliveredStops;
@end
@implementation ModalOracleApplication
@synthesize passes = _passes, eventStop = _eventStop, boundaryStop = _boundaryStop;
@synthesize deliveredStops = _deliveredStops;
- (void)_stopModalSessionWithCode:(NSArray *)request {
    [super _stopModalSessionWithCode:request];
    ++_deliveredStops;
}
- (void)stopFromWorker:(id)unused {
    @autoreleasepool {
        [self stopModalWithCode:74];
        dispatch_semaphore_signal(workerReturned);
    }
}
- (NSModalResponse)runModalSession:(NSModalSession)session {
    ++_passes;
    NSModalResponse result = [super runModalSession:session];
    if (_boundaryStop && result == NSModalResponseContinue) {
        _boundaryStop = NO;
        [NSThread detachNewThreadSelector:@selector(stopFromWorker:)
                                toTarget:self withObject:nil];
        assert(dispatch_semaphore_wait(workerReturned,
                dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC)) == 0);
    }
    return result;
}
- (void)sendEvent:(NSEvent *)event {
    if (_eventStop && event.type == NSEventTypeApplicationDefined) {
        _eventStop = NO;
        [self stopModalWithCode:73];
        return;
    }
    [super sendEvent:event];
}
@end

@interface ModalEnd : NSObject {
    NSInteger _kind;
    NSWindow *_window;
    unsigned _fired;
}
@property NSInteger kind;
@property(retain) NSWindow *window;
@property(readonly) unsigned fired;
- (void)fire:(NSTimer *)timer;
@end
@implementation ModalEnd
@synthesize kind = _kind, window = _window, fired = _fired;
- (void)fire:(NSTimer *)timer {
    ++_fired;
    printf("MODAL TIMER FIRED kind=%ld\n", (long)_kind);
    if (_kind == 0) [NSApp stopModal];
    else if (_kind == 1) [NSApp abortModal];
    else {
        NSEvent *event = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                location:NSZeroPoint modifierFlags:0 timestamp:0
                windowNumber:_window.windowNumber context:nil subtype:0 data1:0 data2:0];
        [NSApp postEvent:event atStart:NO];
    }
}
- (void)dealloc { [_window release]; [super dealloc]; }
@end
static double cpuSeconds(void) {
    struct rusage value;
    assert(getrusage(RUSAGE_SELF, &value) == 0);
    return value.ru_utime.tv_sec + value.ru_utime.tv_usec / 1e6 +
            value.ru_stime.tv_sec + value.ru_stime.tv_usec / 1e6;
}
static void waitForCapturedStop(ModalOracleApplication *app, NSModalSession current,
                               NSUInteger previousDeliveries) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    while (app.deliveredStops == previousDeliveries && [deadline timeIntervalSinceNow] > 0) {
        assert([app runModalSession:current] == NSModalResponseContinue);
        [[NSRunLoop currentRunLoop] runMode:NSModalPanelRunLoopMode
                               beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    assert(app.deliveredStops == previousDeliveries + 1);
    assert([app runModalSession:current] == NSModalResponseContinue);
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        ModalOracleApplication *app = [ModalOracleApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,180,100)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setTitle:@"OrielModalIdleOracle"];
        [window setReleasedWhenClosed:NO];
        for (NSInteger kind = 0; kind < 3; ++kind) {
            ModalEnd *end = [ModalEnd new];
            end.kind = kind;
            end.window = window;
            app.passes = 0;
            app.eventStop = kind == 2;
            NSTimer *timer = [NSTimer timerWithTimeInterval:0.75 target:end
                    selector:@selector(fire:) userInfo:nil repeats:NO];
            [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
            double wall = [NSDate timeIntervalSinceReferenceDate], cpu = cpuSeconds();
            NSModalResponse response = [app runModalForWindow:window];
            wall = [NSDate timeIntervalSinceReferenceDate]-wall;
            cpu = cpuSeconds()-cpu;
            printf("MODAL kind=%ld passes=%lu wall=%.6f cpu=%.6f response=%ld fired=%u\n",
                    (long)kind, (unsigned long)app.passes, wall, cpu, (long)response, end.fired);
            assert(end.fired == 1);
            assert(response == (kind == 0 ? NSModalResponseStop : kind == 1 ? NSModalResponseAbort : 73));
            assert(app.passes < 100);
            [end release];
        }
        workerReturned = dispatch_semaphore_create(0);
        app.boundaryStop = YES;
        app.passes = 0;
        assert([app runModalForWindow:window] == 74);
        assert(app.passes < 100);

        puts("MODAL OFF-MAIN PRE-WAIT STOP WAKE PASS");

        // Queue from a worker while main deliberately stays outside the run loop.
        [NSThread detachNewThreadSelector:@selector(stopFromWorker:) toTarget:app withObject:nil];
        assert(dispatch_semaphore_wait(workerReturned, dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC)) == 0);
        NSModalSession later = [app beginModalSessionForWindow:window];
        assert([app runModalSession:later] == NSModalResponseContinue);
        [app endModalSession:later];
        puts("MODAL OFF-MAIN NO-SESSION DOES NOT STOP LATER SESSION PASS");

        NSModalSession old = [app beginModalSessionForWindow:window];
        NSUInteger delivered = app.deliveredStops;
        [NSThread detachNewThreadSelector:@selector(stopFromWorker:) toTarget:app withObject:nil];
        assert(dispatch_semaphore_wait(workerReturned, dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC)) == 0);
        [app endModalSession:old];
        later = [app beginModalSessionForWindow:window];
        waitForCapturedStop(app, later, delivered);
        assert([app runModalSession:later] == NSModalResponseContinue);
        [app endModalSession:later];
        puts("MODAL OFF-MAIN ENDED SESSION DOES NOT STOP LATER SESSION PASS");

        NSModalSession outer = [app beginModalSessionForWindow:window];
        delivered = app.deliveredStops;
        [NSThread detachNewThreadSelector:@selector(stopFromWorker:) toTarget:app withObject:nil];
        assert(dispatch_semaphore_wait(workerReturned, dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC)) == 0);
        NSModalSession inner = [app beginModalSessionForWindow:window];
        waitForCapturedStop(app, inner, delivered);
        assert([app runModalSession:inner] == NSModalResponseContinue);
        [app endModalSession:inner];
        assert([app runModalSession:outer] == 74);
        [app endModalSession:outer];
        dispatch_release(workerReturned);
        puts("MODAL OFF-MAIN CAPTURED OUTER DOES NOT STOP NESTED SESSION PASS");

        NSModalSession session = [app beginModalSessionForWindow:window];
        double begin = [NSDate timeIntervalSinceReferenceDate];
        assert([app runModalSession:session] == NSModalResponseContinue);
        assert([NSDate timeIntervalSinceReferenceDate]-begin < 0.25);
        [app endModalSession:session];
        [window close];
        [window release];
        puts("MODAL PUBLIC NONBLOCKING AND TIMER STOP ABORT EVENT WAKE PASS");
    }
}
