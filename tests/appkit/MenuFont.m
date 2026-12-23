#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

// NSMenu's font: the menu font of the default size until set, nil restores it, a submenu
// reports its own font rather than its supermenu's, and a copy has the default font (as observed
// on macOS 27.2.1).
static int Check(BOOL ok, const char *what) {
    if (!ok)
        fprintf(stderr, "MENUFONT FAIL %s\n", what);
    return ok ? 0 : 1;
}

int main(void) {
    @autoreleasepool {
        alarm(30);
        [NSApplication sharedApplication];
        NSMenu *menu = [[[NSMenu alloc] initWithTitle:@"Menu"] autorelease];
        NSMenu *submenu = [[[NSMenu alloc] initWithTitle:@"Submenu"] autorelease];
        NSFont *standard = [NSFont menuFontOfSize:0];
        NSFont *large = [NSFont systemFontOfSize:20];
        NSFont *small = [NSFont systemFontOfSize:9];
        int failures = 0;

        failures += Check([[menu font] isEqual:standard], "default is menuFontOfSize:0");

        [menu setSubmenu:submenu forItem:[menu addItemWithTitle:@"Item" action:NULL keyEquivalent:@""]];
        [menu setFont:large];
        failures += Check([[menu font] isEqual:large], "set font");
        failures += Check([[submenu font] isEqual:standard], "submenu keeps its own font");

        NSMenu *copy = [[menu copy] autorelease];
        failures += Check([[copy font] isEqual:standard], "copy has the default font");

        [submenu setFont:small];
        failures += Check([[submenu font] isEqual:small], "submenu font");
        [submenu setFont:nil];
        failures += Check([[submenu font] isEqual:standard], "nil restores the default");

        if (failures)
            return 1;
        puts("MENUFONT PASS");
    }
    return 0;
}
