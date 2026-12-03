#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
                                                       styleMask:NSWindowStyleMaskTitled
                                                         backing:NSBackingStoreBuffered
                                                           defer:YES];
        assert([window respondsToSelector:@selector(hasActiveWindowSharingSession)]);
        assert(![window hasActiveWindowSharingSession]);
        [window release];
        printf("Window sharing session: PASS\n");
    }
    return 0;
}
