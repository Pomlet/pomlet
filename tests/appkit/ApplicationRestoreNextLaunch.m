#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

// Private and undocumented; see the QUIRK comment in AppKit's NSStateRestoration.m.
@interface NSApplication (RestoreNextLaunch)
- (BOOL)shouldRestoreStateOnNextLaunch;
@end

int main(void) {
    @autoreleasepool {
        alarm(30);
        [NSApplication sharedApplication];

        if (![NSApp respondsToSelector:@selector(shouldRestoreStateOnNextLaunch)]) {
            fprintf(stderr, "RESTORE FAIL no -shouldRestoreStateOnNextLaunch\n");
            return 1;
        }
        // Without a log out that reopens windows, only NSQuitAlwaysKeepsWindows keeps them.
        if ([NSApp shouldRestoreStateOnNextLaunch]) {
            fprintf(stderr, "RESTORE FAIL kept without a log out\n");
            return 1;
        }
        puts("RESTORE PASS");
    }
    return 0;
}
