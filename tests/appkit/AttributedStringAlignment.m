#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"one two\nthree"];
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        [style setHeadIndent:13];
        [style setAlignment:NSTextAlignmentRight];
        [text addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(0, 4)];
        [text addAttribute:NSForegroundColorAttributeName value:[NSColor redColor] range:NSMakeRange(0, text.length)];
        [text setAlignment:NSTextAlignmentCenter range:NSMakeRange(1, 5)];
        NSParagraphStyle *first = [text attribute:NSParagraphStyleAttributeName atIndex:1 effectiveRange:NULL];
        NSParagraphStyle *second = [text attribute:NSParagraphStyleAttributeName atIndex:4 effectiveRange:NULL];
        assert(first.alignment == NSTextAlignmentCenter && first.headIndent == 13);
        assert(second.alignment == NSTextAlignmentCenter);
        assert([[text attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL] alignment] == NSTextAlignmentRight);
        assert([text attribute:NSParagraphStyleAttributeName atIndex:6 effectiveRange:NULL] == nil);
        assert(style.alignment == NSTextAlignmentRight);
        assert([[text attribute:NSForegroundColorAttributeName atIndex:1 effectiveRange:NULL] isEqual:[NSColor redColor]]);
        [text setAlignment:NSTextAlignmentLeft range:NSMakeRange(text.length, 0)];
        NSAttributedString *before = [text copy];
        BOOL rejected = NO;
        @try {
            [text setAlignment:NSTextAlignmentLeft range:NSMakeRange(1, NSUIntegerMax)];
        } @catch (NSException *exception) {
            rejected = YES;
        }
        assert(rejected && [text isEqualToAttributedString:before]);
        [before release];
        [style release];
        [text release];
    }
    puts("ATTRIBUTED ALIGNMENT PASS mixed styles, preserved properties and empty range");
}
