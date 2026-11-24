#import <AppKit/AppKit.h>
#import "NSViewFittingSize.h"
#include <stdio.h>
#include <stdlib.h>

@interface InvalidationField : NSTextField
@property unsigned invalidations;
@end

@implementation InvalidationField
- (void)invalidateIntrinsicContentSize {
    ++_invalidations;
    [super invalidateIntrinsicContentSize];
}
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        InvalidationField *field = [[InvalidationField alloc] initWithFrame:NSMakeRect(3, 4, 100, 30)];
        field.stringValue = @"fixture fixture";
        field.font = [NSFont systemFontOfSize:13];
        field.bezeled = NO;
        field.bordered = NO;
        field.editable = NO;
        field.drawsBackground = NO;
        NSRect originalFrame = field.frame;

        for (unsigned operation = 0; operation < 6; ++operation) {
            NSSize before = field.intrinsicContentSize;
            field.invalidations = 0;
            switch (operation) {
            case 0:
            case 1:
                field.preferredMaxLayoutWidth = 20;
                break;
            case 2:
            case 3:
                field.drawsBackground = YES;
                break;
            case 4:
            case 5:
                field.editable = YES;
                break;
            }

            NSSize after = field.intrinsicContentSize;
            NSSize fitting = NSZeroSize;
            NSError *error = nil;
            if (!NSViewCalculateFittingSize(field, &fitting, &error)) {
                fprintf(stderr, "FAIL private fitting query operation=%u code=%ld\n",
                        operation, (long)error.code);
                return 21;
            }
            require(fitting.height == after.height, "private query observes current intrinsic height");
            require(NSEqualRects(originalFrame, field.frame), "private query preserves frame");

            // Darling's new setters explicitly invalidate changed inputs. Native AppKit
            // bypasses this public override for background/editability; this is an owned test.
            unsigned expected = operation % 2 == 0 ? 1 : 0;
            require(field.invalidations == expected, "changed/repeated setter invalidation count");
            printf("INVALIDATE operation=%u count=%u before=%g,%g after=%g,%g fitting=%g,%g\n",
                    operation, field.invalidations, before.width, before.height,
                    after.width, after.height, fitting.width, fitting.height);
        }

        [field release];
        puts("PASS field invalidation=6");
    }
    return 0;
}
