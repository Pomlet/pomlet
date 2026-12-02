// A text field whose attributed string mixes a regular and a semibold run, as
// SwiftUI's concatenated Text in Word's first-run screen ("Already have a subscription? Sign in").
// The second run starts where the first ends, so the drawn line is as wide as both runs apart, and
// all ink has the text color.
#import <AppKit/AppKit.h>
#include <stdio.h>

static NSFont *font(BOOL bold) {
    return bold ? [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold] : [NSFont systemFontOfSize:15];
}

static NSAttributedString *runs(NSString *first, NSString *second) {
    NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] init] autorelease];
    if (first)
        [text appendAttributedString:[[[NSAttributedString alloc] initWithString:first
                attributes:@{NSFontAttributeName:font(NO), NSForegroundColorAttributeName:[NSColor blueColor]}] autorelease]];
    if (second)
        [text appendAttributedString:[[[NSAttributedString alloc] initWithString:second
                attributes:@{NSFontAttributeName:font(YES), NSForegroundColorAttributeName:[NSColor blueColor]}] autorelease]];
    return text;
}

static NSUInteger strayPixels;

// The columns from the first to the last one with ink; ink that is not blue counts as stray.
static NSUInteger inkWidth(NSAttributedString *value) {
    NSTextField *field = [NSTextField labelWithAttributedString:value];
    [field setFrame:NSMakeRect(0, 0, 400, 24)];
    NSBitmapImageRep *bitmap = [field bitmapImageRepForCachingDisplayInRect:field.bounds];
    [field cacheDisplayInRect:field.bounds toBitmapImageRep:bitmap];
    NSInteger first = -1, last = -1;
    for (NSInteger x = 0; x < bitmap.pixelsWide; x++)
        for (NSInteger y = 0; y < bitmap.pixelsHigh; y++) {
            NSColor *color = [[bitmap colorAtX:x y:y] colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];
            if (color.alphaComponent > 0.25 && color.blueComponent < 0.5)
                ++strayPixels;
        }
    for (NSInteger x = 0; x < bitmap.pixelsWide; x++)
        for (NSInteger y = 0; y < bitmap.pixelsHigh; y++) {
            NSColor *color = [[bitmap colorAtX:x y:y] colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];
            if (color.alphaComponent > 0.5 && color.blueComponent > 0.5) {
                if (first < 0) first = x;
                last = x;
                break;
            }
        }
    return first < 0 ? 0 : (NSUInteger)(last - first + 1);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *first = @"Already have a subscription? ", *second = @"Sign in";
        NSAttributedString *both = runs(first, second);
        NSUInteger whole = inkWidth(both);
        CGFloat advance = [both size].width;
        CGFloat firstAdvance = [runs(first, nil) size].width;
        NSUInteger secondInk = inkWidth(runs(nil, second));
        printf("whole=%lu measured=%g firstAdvance=%g secondInk=%lu stray=%lu\n", (unsigned long)whole, advance,
               firstAdvance, (unsigned long)secondInk, (unsigned long)strayPixels);
        if (strayPixels) {
            printf("MIXED FONT RUNS FAIL ink outside the text color\n");
            return 1;
        }
        // The second run's ink ends at the first run's advance plus its own ink, within rounding.
        if (fabs((CGFloat)whole - (firstAdvance + secondInk)) > 3 || whole > advance + 2) {
            printf("MIXED FONT RUNS FAIL second run is not placed after the first\n");
            return 1;
        }
        printf("MIXED FONT RUNS PASS\n");
    }
    return 0;
}
