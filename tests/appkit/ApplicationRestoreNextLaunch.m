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
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSString *key = @"NSQuitAlwaysKeepsWindows";

        // It reports NSQuitAlwaysKeepsWindows as set at the first call and keeps that answer,
        // as observed on macOS 27.2.1.
        [defaults setBool:YES forKey:key];
        BOOL first = [NSApp shouldRestoreStateOnNextLaunch];
        [defaults setBool:NO forKey:key];
        BOOL later = [NSApp shouldRestoreStateOnNextLaunch];
        [defaults removeObjectForKey:key];
        if (!first || !later) {
            fprintf(stderr, "RESTORE FAIL first=%d later=%d\n", first, later);
            return 1;
        }

        puts("RESTORE PASS");
    }
    return 0;
}
