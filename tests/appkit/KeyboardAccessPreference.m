#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        assert([app respondsToSelector:@selector(isFullKeyboardAccessEnabled)]);
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSDictionary *saved = [[defaults volatileDomainForName:NSArgumentDomain] copy];
        NSMutableDictionary *arguments = [NSMutableDictionary dictionaryWithDictionary:saved ?: @{}];
        const NSInteger modes[] = {0, 1, 2, 3, 4, 0};
        const BOOL expected[] = {NO, NO, YES, YES, NO, NO};
        for (unsigned i = 0; i < sizeof(modes) / sizeof(modes[0]); i++) {
            [arguments setObject:@(modes[i]) forKey:@"AppleKeyboardUIMode"];
            [defaults setVolatileDomain:arguments forName:NSArgumentDomain];
            assert(app.fullKeyboardAccessEnabled == expected[i]);
        }
        [defaults setVolatileDomain:saved ?: @{} forName:NSArgumentDomain];
        [saved release];
    }
    puts("KEYBOARD ACCESS PASS live preference changes and independent menu-navigation bit");
}
