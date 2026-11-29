// -stopModalWithCode: from a worker thread while the main thread begins and ends modal
// sessions must neither crash nor stop a session it did not see as current.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdatomic.h>
#include <stdio.h>

static atomic_bool done;

@interface Stopper : NSObject
@end

@implementation Stopper
- (void)run:(id)unused {
    @autoreleasepool {
        while (!atomic_load(&done))
            [NSApp stopModalWithCode:NSModalResponseContinue];
    }
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 80, 60)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
        Stopper *stopper = [Stopper new];

        [NSThread detachNewThreadSelector:@selector(run:) toTarget:stopper withObject:nil];
        for (int i = 0; i != 2000; ++i) {
            @autoreleasepool {
                NSModalSession outer = [NSApp beginModalSessionForWindow:window];
                NSModalSession inner = [NSApp beginModalSessionForWindow:window];
                [NSApp endModalSession:inner];
                assert([NSApp runModalSession:outer] == NSModalResponseContinue);
                [NSApp endModalSession:outer];
            }
        }
        atomic_store(&done, true);
        assert([NSApp modalWindow] == nil);
        puts("PASS modal stack survives stops from another thread");
    }
    return 0;
}
