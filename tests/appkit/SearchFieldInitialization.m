#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface OwnedSearchField : NSSearchField
@end
@implementation OwnedSearchField
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SEARCH FIELD FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (Class type in @[[NSSearchField class], [OwnedSearchField class]]) {
            check([type cellClass] == [NSSearchFieldCell class], "default cell class");
            NSSearchField *field = [[type alloc] initWithFrame:NSMakeRect(0, 0, 180, 22)];
            NSSearchFieldCell *cell = (id)[field cell];
            check([cell isKindOfClass:[NSSearchFieldCell class]], "constructed search cell");
            check([[cell searchButtonCell] isKindOfClass:[NSButtonCell class]], "search button");
            check([[cell cancelButtonCell] isKindOfClass:[NSButtonCell class]], "cancel button");
            [field setRecentSearches:@[@"Owned search"]];
            check([[field recentSearches] isEqualToArray:@[@"Owned search"]], "search API forwarding");
            [field release];
        }

        NSTextField *text = [[NSTextField alloc] initWithFrame:NSZeroRect];
        check(![[text cell] isKindOfClass:[NSSearchFieldCell class]], "ordinary text field unchanged");
        [text release];
        puts("SEARCH FIELD PASS defaults, subclass, buttons, search properties");
    }
    return 0;
}
