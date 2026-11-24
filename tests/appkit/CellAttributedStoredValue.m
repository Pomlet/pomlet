#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface NilStringCell : NSCell @end
@implementation NilStringCell
- (NSString *)stringValue { return nil; }
@end
@interface NilStringTextFieldCell : NSTextFieldCell @end
@implementation NilStringTextFieldCell
- (NSString *)stringValue { return nil; }
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "CELL ATTRIBUTED FAIL %s\n", message);
        exit(25);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (Class cls in @[[NilStringCell class], [NilStringTextFieldCell class]]) {
            NSCell *cell = [[cls alloc] initTextCell:@"Stored text"];
            check(cell.stringValue == nil, "subclass string getter is active");
            check([cell.attributedStringValue.string isEqual:@"Stored text"],
                    "attributed value uses stored text instead of overridden getter");
            cell.objectValue = nil;
            check([cell.attributedStringValue.string isEqual:@""], "nil stored value becomes empty text");
            cell.objectValue = [[[NSAttributedString alloc] initWithString:@"Rich text"] autorelease];
            check([cell.attributedStringValue.string isEqual:@"Rich text"], "stored attributed text remains intact");
            [cell release];
        }
        puts("CELL ATTRIBUTED PASS stored text, nil override, empty value, attributed input");
    }
    return 0;
}
