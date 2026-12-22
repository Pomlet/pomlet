#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

// -[NSTextField allowsDefaultTighteningForTruncation] is NO by default and kept by the cell:
// the field's cell answers it, a copy of the cell keeps it, and a field with a new cell is
// back to NO (as observed on macOS 27.2.1).
@interface NSCell (Tightening)
@property BOOL allowsDefaultTighteningForTruncation;
@end

static int Check(BOOL ok, const char *what) {
    if (!ok)
        fprintf(stderr, "TIGHTENING FAIL %s\n", what);
    return ok ? 0 : 1;
}

int main(void) {
    @autoreleasepool {
        alarm(30);
        [NSApplication sharedApplication];
        NSTextField *field = [NSTextField labelWithString:@"Label"];
        NSCell *cell = [field cell];
        int failures = 0;

        failures += Check(![field allowsDefaultTighteningForTruncation], "default is NO");
        failures += Check([cell respondsToSelector:@selector(setAllowsDefaultTighteningForTruncation:)], "cell answers");

        [field setAllowsDefaultTighteningForTruncation:YES];
        failures += Check([field allowsDefaultTighteningForTruncation], "set on the field");
        failures += Check([cell allowsDefaultTighteningForTruncation], "kept by the cell");

        NSTextField *other = [[[NSTextField alloc] initWithFrame:NSZeroRect] autorelease];
        [other setCell:[[cell copy] autorelease]];
        failures += Check([other allowsDefaultTighteningForTruncation], "a copied cell keeps it");
        [other setCell:[[[NSTextFieldCell alloc] initTextCell:@"New"] autorelease]];
        failures += Check(![other allowsDefaultTighteningForTruncation], "a new cell is NO");

        if (failures)
            return 1;
        puts("TIGHTENING PASS");
    }
    return 0;
}
