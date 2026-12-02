#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "TOOLBAR CENTERED IDENTIFIERS FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:@"org.pomlet.tests.CenteredIdentifiers"];
        check(toolbar.centeredItemIdentifier == nil, "no default legacy identifier");
        check(toolbar.centeredItemIdentifiers != nil && toolbar.centeredItemIdentifiers.count == 0,
              "default empty set");

        toolbar.centeredItemIdentifier = @"Owned center";
        check([toolbar.centeredItemIdentifiers isEqualToSet:[NSSet setWithObject:@"Owned center"]],
              "legacy setter updates identifier set");

        NSMutableSet *identifiers = [NSMutableSet setWithArray:@[@"Owned first", @"Owned second"]];
        toolbar.centeredItemIdentifiers = identifiers;
        [identifiers addObject:@"Later mutation"];
        check(toolbar.centeredItemIdentifiers.count == 2, "set membership copied");
        check([toolbar.centeredItemIdentifiers containsObject:toolbar.centeredItemIdentifier],
              "legacy getter belongs to identifier set");

        toolbar.centeredItemIdentifier = nil;
        check(toolbar.centeredItemIdentifiers.count == 0 && toolbar.centeredItemIdentifier == nil,
              "legacy nil clears identifiers");

        NSSet *emptyInput = nil;
        toolbar.centeredItemIdentifiers = emptyInput;
        check(toolbar.centeredItemIdentifiers != nil && toolbar.centeredItemIdentifiers.count == 0,
              "nil set normalized to empty");
        check(toolbar.items.count == 0, "identifiers do not construct toolbar items");
        [toolbar release];
        puts("TOOLBAR CENTERED IDENTIFIERS PASS legacy bridge, copied membership, defaults");
    }
    return 0;
}
