#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        assert([app respondsToSelector:@selector(isFullKeyboardAccessEnabled)]);
        // The preference is read through CFPreferences on every call, so changes from other processes apply.
        CFStringRef key = CFSTR("AppleKeyboardUIMode");
        CFPropertyListRef saved = CFPreferencesCopyAppValue(key, kCFPreferencesCurrentApplication);
        const int modes[] = {0, 1, 2, 3, 4, 0};
        const BOOL expected[] = {NO, NO, YES, YES, NO, NO};
        for (unsigned i = 0; i < sizeof(modes) / sizeof(modes[0]); i++) {
            CFNumberRef mode = CFNumberCreate(NULL, kCFNumberIntType, &modes[i]);
            CFPreferencesSetAppValue(key, mode, kCFPreferencesCurrentApplication);
            CFRelease(mode);
            assert(app.fullKeyboardAccessEnabled == expected[i]);
        }
        CFPreferencesSetAppValue(key, saved, kCFPreferencesCurrentApplication);
        if (saved)
            CFRelease(saved);
    }
    puts("KEYBOARD ACCESS PASS live preference changes and independent menu-navigation bit");
}
