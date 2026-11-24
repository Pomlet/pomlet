#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface CustomLabel : NSTextField
@end
@implementation CustomLabel
@end

static void checkWrappingLabels(void) {
    for (Class cls in @[[NSTextField class], [CustomLabel class]]) {
        for (NSString *value in @[@"", @"Hello world", @"two\nlines"]) {
            NSTextField *wrapped = [cls wrappingLabelWithString:value];
            NSTextField *plain = [cls labelWithString:value];
            assert([wrapped class] == cls && [wrapped.stringValue isEqualToString:value]);
            assert(!wrapped.editable && wrapped.selectable && !wrapped.bezeled &&
                   !wrapped.bordered && !wrapped.drawsBackground);
            assert(wrapped.cell.wraps && !wrapped.cell.scrollable && !wrapped.cell.usesSingleLineMode);
            assert(wrapped.cell.lineBreakMode == NSLineBreakByWordWrapping);
            assert(!plain.cell.wraps && plain.cell.lineBreakMode == NSLineBreakByClipping);
            assert(wrapped.maximumNumberOfLines == 0 && wrapped.preferredMaxLayoutWidth == 0);
            assert(wrapped.translatesAutoresizingMaskIntoConstraints && wrapped.autoresizingMask == NSViewNotSizable);
            assert(NSEqualRects(wrapped.frame, plain.frame));
            CGFloat naturalHeight = wrapped.intrinsicContentSize.height;
            wrapped.preferredMaxLayoutWidth = 30;
            if ([value isEqualToString:@"Hello world"])
                assert(wrapped.intrinsicContentSize.height > naturalHeight);
        }
        NSString *missing = nil;
        for (NSString *name in @[@"labelWithString:", @"wrappingLabelWithString:"]) {
            BOOL rejected = NO;
            @try {
                [cls performSelector:NSSelectorFromString(name) withObject:missing];
            } @catch (NSException *exception) {
                rejected = [exception.name isEqualToString:NSInternalInconsistencyException];
            }
            assert(rejected);
        }
    }
    puts("PASS plain and wrapping labels: defaults+subclass+wrapping+nil");
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    checkWrappingLabels();
    NSDictionary *attributes = @{NSFontAttributeName:[NSFont systemFontOfSize:17],
                                  NSForegroundColorAttributeName:[NSColor blueColor]};
    NSAttributedString *value = [[[NSAttributedString alloc]
        initWithString:@"Read-only mode" attributes:attributes] autorelease];
    NSTextField *label = [CustomLabel labelWithAttributedString:value];
    assert([label isKindOfClass:[CustomLabel class]]);
    assert([[label attributedStringValue] isEqualToAttributedString:value]);
    printf("attributed label editable=%d selectable=%d bezel=%d border=%d background=%d frame=%g,%g\n",
           label.editable, label.selectable, label.bezeled, label.bordered,
           label.drawsBackground, label.frame.size.width, label.frame.size.height);
    fflush(stdout);
    assert(!label.editable && !label.selectable && !label.bezeled && !label.bordered && !label.drawsBackground);
    assert(label.frame.size.width > 0 && label.frame.size.height > 0);
    puts("PASS attributed label factory preserves subclass, attributes and label presentation");
} }
