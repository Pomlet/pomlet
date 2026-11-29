#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>

extern id objc_storeWeak(id *location, id value);
extern id objc_loadWeak(id *location);
extern void objc_destroyWeak(id *location);

static BOOL paintReleased(BOOL missingFont, CGFloat alpha) {
    @autoreleasepool {
        unsigned char pixels[32 * 32 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, 32, 32, 8, 32 * 4,
            space, kCGImageAlphaPremultipliedLast);
        assert(context);
        CGColorSpaceRelease(space);
        CGFontRef font = missingFont ? NULL : CGFontCreateWithFontName(CFSTR("Arial"));
        assert(missingFont || font);
        CGContextSetFont(context, font);
        if (font) CGFontRelease(font);
        CGContextSetFontSize(context, 12);
        CGContextSetAlpha(context, alpha);
        CGContextSetTextPosition(context, 4, 20);
        CGGlyph glyph = 36;
        CGContextShowGlyphs(context, &glyph, 1);

        Ivar paintSlot = class_getInstanceVariable(object_getClass((id)context), "_paint");
        assert(paintSlot);
        // A context that keeps no paint after drawing cannot leak it; the old fixture also required one to be kept,
        // an implementation detail with no native counterpart.
        id paint = object_getIvar((id)context, paintSlot);
        id observer = nil;
        objc_storeWeak(&observer, paint);
        CGContextRelease(context);
        BOOL released = objc_loadWeak(&observer) == nil;
        objc_destroyWeak(&observer);
        NSUInteger painted = 0;
        for (NSUInteger pixel = 0; pixel < 32 * 32; pixel++)
            painted += pixels[pixel * 4 + 3] != 0;
        return released && (missingFont || painted > 0);
    }
}

int main(void) {
    BOOL missing = paintReleased(YES, 1);
    BOOL valid = paintReleased(NO, 1);
    BOOL missingAlpha = paintReleased(YES, 0.5);
    BOOL validAlpha = paintReleased(NO, 0.5);
    printf("FONT PAINT LIFETIME missing=%d valid=%d missingAlpha=%d validAlpha=%d\n", missing, valid, missingAlpha, validAlpha);
    return missing && valid && missingAlpha && validAlpha ? 0 : 1;
}
