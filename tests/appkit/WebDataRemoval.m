#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#import <dispatch/dispatch.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc == 2);
        void *library = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
        assert(library);
        NSString **memoryCache = dlsym(library, "WKWebsiteDataTypeMemoryCache");
        assert(memoryCache && *memoryCache);
        [NSApplication sharedApplication];
        BOOL passed = YES;
        for (NSString *mode in @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode]) {
            WKWebsiteDataStore *store = [NSClassFromString(@"WKWebsiteDataStore") nonPersistentDataStore];
            __block NSUInteger calls = 0;
            __block BOOL mainThread = YES;
            [store removeDataOfTypes:[NSSet setWithObject:*memoryCache]
                modifiedSince:[NSDate distantPast] completionHandler:^{
                    calls++;
                    mainThread &= [NSThread isMainThread];
                }];
            BOOL asynchronous = calls == 0;
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                @autoreleasepool {
                    [store removeDataOfTypes:[NSSet setWithObject:*memoryCache]
                        modifiedSince:[NSDate distantPast] completionHandler:^{
                            calls++;
                            mainThread &= [NSThread isMainThread];
                        }];
                }
            });
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:4];
            while (calls < 2 && [deadline timeIntervalSinceNow] > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                    inMode:mode dequeue:YES];
                if (event) [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
            printf("WEB DATA REMOVAL modal=%d callbacks=%lu main=%d asynchronous=%d\n",
                [mode isEqualToString:NSModalPanelRunLoopMode],
                (unsigned long)calls, mainThread, asynchronous);
            passed &= calls == 2 && mainThread && asynchronous;
        }
        return passed ? 0 : 1;
    }
}
