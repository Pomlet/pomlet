#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        assert(font != NULL);
        const void *keys[] = {kCTFontAttributeName};
        const void *values[] = {font};
        CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 1,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFAttributedStringRef string = CFAttributedStringCreate(NULL,
            CFSTR("Word wrapped label"), attributes);
        assert(string != NULL);
        CFIndex length = CFAttributedStringGetLength(string);
        CTFramesetterRef setter = CTFramesetterCreateWithAttributedString(string);
        assert(setter != NULL);
        CFRelease(string);
        CFRelease(attributes);
        CFRelease(font);

        CFRange fit = CFRangeMake(-1, -1);
        CGSize size = CTFramesetterSuggestFrameSizeWithConstraints(setter,
            CFRangeMake(0, length), NULL, CGSizeMake(1000000, 1000000), &fit);
        assert(isfinite(size.width) && size.width > 0);
        assert(isfinite(size.height) && size.height > 0);
        assert(fit.location == 0 && fit.length == length);
        CGPathRef path = CGPathCreateWithRect(
            CGRectMake(0, 0, ceil(size.width) + 1, ceil(size.height) + 1), NULL);
        assert(path != NULL);
        CTFrameRef frame = CTFramesetterCreateFrame(setter,
            CFRangeMake(0, length), path, NULL);
        assert(frame != NULL);
        CFRelease(path);
        CFRelease(setter);

        assert(CTFrameGetPath(frame) != NULL);
        CFRange visible = CTFrameGetVisibleStringRange(frame);
        assert(visible.location == 0 && visible.length == length);
        CFArrayRef lines = CTFrameGetLines(frame);
        assert(lines != NULL && CFArrayGetCount(lines) > 0);
        CTLineRef first = (CTLineRef)CFArrayGetValueAtIndex(lines, 0);
        assert(first != NULL && CTLineGetGlyphCount(first) > 0);
        CGPoint origin = {NAN, NAN};
        CTFrameGetLineOrigins(frame, CFRangeMake(0, 1), &origin);
        assert(isfinite(origin.x) && isfinite(origin.y));
        printf("PASS CoreText framesetter/frame ownership and populated geometry: %.3fx%.3f, %ld lines\n",
            size.width, size.height, (long)CFArrayGetCount(lines));
        CFRelease(frame);
    }
    return 0;
}
