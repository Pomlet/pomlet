#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "STRING BOUNDS FAIL %s\n", message);
        exit(30);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *text = @"one two three four five six";
        check([text respondsToSelector:@selector(boundingRectWithSize:options:attributes:context:)], "context measurement API exists");
        NSFont *font = [NSFont fontWithName:@"Courier" size:12];
        check(font != nil, "fixture font is available");
        NSDictionary *attributes = @{NSFontAttributeName:font};
        NSStringDrawingContext *context = [NSStringDrawingContext new];
        // actualScaleFactor before any measurement is unrecorded on macOS; UIFoundation starts it at 1.
        check(context.minimumScaleFactor == 0 && NSEqualRects(context.totalBounds, NSZeroRect),
              "new context has no previous measurement");
        NSSize limit = NSMakeSize(50, 200);
        NSRect single = [text boundingRectWithSize:limit options:0 attributes:attributes context:context];
        check(single.origin.y < 0 && single.size.width > 0 && single.size.width <= 50 && single.size.height > 0,
              "single line is baseline-relative and constrained horizontally");
        check(NSEqualRects(single, context.totalBounds) && context.actualScaleFactor == 1, "context records measurement");
        NSRect nilContext = [text boundingRectWithSize:limit options:0 attributes:attributes context:nil];
        check(NSEqualRects(single, nilContext), "nil context gives identical bounds");
        NSRect wrapped = [text boundingRectWithSize:limit options:NSStringDrawingUsesLineFragmentOrigin attributes:attributes context:context];
        check(wrapped.origin.y == 0 && wrapped.size.width <= 50 && wrapped.size.height > single.size.height * 2,
              "line-fragment option wraps the paragraph");
        NSRect empty = [@"" boundingRectWithSize:limit options:NSStringDrawingUsesLineFragmentOrigin attributes:attributes context:context];
        // Whether an empty string keeps a line height is unrecorded on macOS; only its width is checked.
        check(empty.size.width == 0, "empty string has no width");
        NSAttributedString *attributed = [[NSAttributedString alloc] initWithString:text attributes:attributes];
        NSRect attributedBounds = [attributed boundingRectWithSize:limit options:NSStringDrawingUsesLineFragmentOrigin context:context];
        check(NSEqualRects(wrapped, attributedBounds) && NSEqualRects(attributedBounds, context.totalBounds),
              "attributed and plain strings share layout and context state");
        for (NSUInteger index = 0; index < 2; index++) {
            NSStringDrawingOptions options = index ? NSStringDrawingUsesLineFragmentOrigin : 0;
            NSRect legacy = [attributed boundingRectWithSize:limit options:options];
            NSRect measured = [attributed boundingRectWithSize:limit options:options context:nil];
            check(measured.size.width > 0 && measured.size.height > 0 && NSEqualRects(legacy, measured),
                  "context-free attributed bounds preserve layout options");
        }
        NSRect first = [@"one\ntwo" boundingRectWithSize:limit options:0 attributes:attributes context:nil];
        check(fabs(first.size.height - single.size.height) < 0.01, "single-line mode stops at newline");
        context.minimumScaleFactor = 0.5;
        (void)[text boundingRectWithSize:NSMakeSize(50, 20) options:0 attributes:attributes context:context];
        check(context.actualScaleFactor == 1, "bounds query preserves natural font scale");
        NSRect pair = [@"ab" boundingRectWithSize:NSMakeSize(1000, 200) options:0 attributes:attributes context:nil];
        NSMutableDictionary *kerned = [[attributes mutableCopy] autorelease];
        [kerned setObject:@3 forKey:NSKernAttributeName];
        NSRect spaced = [@"ab" boundingRectWithSize:NSMakeSize(1000, 200) options:0 attributes:kerned context:nil];
        check(spaced.size.width > pair.size.width, "AppKit kerning reaches the layout backend");
        NSMutableAttributedString *mixed = [[[NSMutableAttributedString alloc] initWithString:@"ab" attributes:attributes] autorelease];
        [mixed addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"Courier" size:24] range:NSMakeRange(1, 1)];
        NSRect mixedBounds = [mixed boundingRectWithSize:NSMakeSize(1000, 200) options:0 context:nil];
        check(mixedBounds.size.width > pair.size.width && mixedBounds.size.height > pair.size.height,
              "font runs retain their individual sizes");
        NSRect mixedLegacy = [mixed boundingRectWithSize:NSMakeSize(1000, 200) options:0];
        check(NSEqualRects(mixedBounds, mixedLegacy), "context-free bounds preserve mixed font runs");
        NSAttributedString *multiline = [[[NSAttributedString alloc] initWithString:@"one\ntwo" attributes:attributes] autorelease];
        NSRect multilineBounds = [multiline boundingRectWithSize:limit options:NSStringDrawingUsesLineFragmentOrigin];
        check(multilineBounds.size.height > first.size.height, "context-free line fragments retain newlines");
        [attributed release];
        [context release];
        puts("STRING BOUNDS PASS context state, nil context, baseline, wrapping and attributed layout");
    }
    return 0;
}
