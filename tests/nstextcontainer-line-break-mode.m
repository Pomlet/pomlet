// -[NSTextContainer lineBreakMode] (macOS 10.11): the documentation gives NSLineBreakByWordWrapping as the
// default, and the property reads back what was set
// (developer.apple.com/documentation/appkit/nstextcontainer/linebreakmode). No display needed. MRC.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    @autoreleasepool {
        NSTextContainer *container = [[[NSTextContainer alloc] initWithSize: NSMakeSize(100, 100)] autorelease];
        CHECK([container lineBreakMode] == NSLineBreakByWordWrapping);

        [container setLineBreakMode: NSLineBreakByTruncatingTail];
        CHECK([container lineBreakMode] == NSLineBreakByTruncatingTail);

        CHECK([[[[NSTextContainer alloc] init] autorelease] lineBreakMode] == NSLineBreakByWordWrapping);
    }
    if (failures == 0)
        puts("PASS");
    return failures != 0;
}
