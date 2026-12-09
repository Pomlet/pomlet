// Guest test: NSTouchBar keeps its customization, principal, escape-key and template item
// properties as documented, finds template items by identifier, and is never visible without
// Touch Bar hardware. Prints PASS.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSTouchBar *bar = [[NSTouchBar alloc] init];
        assert([bar principalItemIdentifier] == nil && [bar templateItems] == nil);
        assert(![bar isVisible]);

        NSMutableString *principal = [NSMutableString stringWithString: @"com.example.principal"];
        [bar setPrincipalItemIdentifier: principal];
        [principal appendString: @".changed"];
        assert([[bar principalItemIdentifier] isEqual: @"com.example.principal"]);

        [bar setEscapeKeyReplacementItemIdentifier: @"com.example.escape"];
        [bar setCustomizationIdentifier: @"com.example.bar"];
        [bar setCustomizationAllowedItemIdentifiers: @[@"a", @"b"]];
        [bar setCustomizationRequiredItemIdentifiers: @[@"a"]];
        assert([[bar escapeKeyReplacementItemIdentifier] isEqual: @"com.example.escape"]);
        assert([[bar customizationIdentifier] isEqual: @"com.example.bar"]);
        assert([[bar customizationAllowedItemIdentifiers] count] == 2);
        assert([[bar customizationRequiredItemIdentifiers] isEqual: @[@"a"]]);

        NSTouchBarItem *item = [[NSTouchBarItem alloc] initWithIdentifier: @"com.example.item"];
        [bar setTemplateItems: [NSSet setWithObject: item]];
        assert([bar itemForIdentifier: @"com.example.item"] == item);
        assert([bar itemForIdentifier: @"com.example.missing"] == nil);

        [bar setPrincipalItemIdentifier: nil];
        assert([bar principalItemIdentifier] == nil);
        [item release];
        [bar release];
    }
    printf("Touch bar properties: PASS\n");
    return 0;
}
