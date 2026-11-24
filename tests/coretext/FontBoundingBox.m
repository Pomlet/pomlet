#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static void checkRect(CGRect actual, CGRect expected) {
    assert(isfinite(actual.origin.x) && isfinite(actual.origin.y));
    assert(fabs(actual.origin.x - expected.origin.x) < 1e-8);
    assert(fabs(actual.origin.y - expected.origin.y) < 1e-8);
    assert(fabs(actual.size.width - expected.size.width) < 1e-8);
    assert(fabs(actual.size.height - expected.size.height) < 1e-8);
}

static void checkFont(CTFontRef font) {
    CGFontRef graphics = CTFontCopyGraphicsFont(font, NULL);
    assert(graphics != NULL);
    CGRect design = CGFontGetFontBBox(graphics);
    assert(design.size.width > 0 && design.size.height > 0);
    CGFloat scale = CTFontGetSize(font) / CGFontGetUnitsPerEm(graphics);
    CGRect expected = CGRectMake(design.origin.x * scale, design.origin.y * scale,
            design.size.width * scale, design.size.height * scale);
    checkRect(CTFontGetBoundingBox(font), expected);
    CGFontRelease(graphics);
}

int main(void) {
    @autoreleasepool {
        const CGFloat sizes[] = {9, 12, 23.5};
        for (unsigned i = 0; i < sizeof(sizes) / sizeof(sizes[0]); i++) {
            CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), sizes[i], NULL);
            assert(font != NULL);
            checkFont(font);
            CFRelease(font);

            NSFont *appkit = [NSFont fontWithName:@"Helvetica" size:sizes[i]];
            assert(appkit != nil);
            checkFont((CTFontRef)appkit);
            checkRect([appkit boundingRectForFont], CTFontGetBoundingBox((CTFontRef)appkit));
        }
        puts("PASS CoreText and NSFont bounding boxes scale all four design coordinates");
    }
    return 0;
}
