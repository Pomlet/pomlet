#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define W 612
#define H 25
#ifdef POMLET_DEJAVU_CONTROL
static const CGGlyph glyphs[] = {43,72,79,79,82,3,73,85,82,80,3,39,68,85,79,76};
#define EXPECTED_GLYPH_COUNT 6253
#else
#define EXPECTED_GLYPH_COUNT 6444
static const CGGlyph glyphs[] = {44,286,367,367,381,3,296,396,381,373,3,24,258,396,367,349};
#endif
static const CGPoint positions[] = {
    {254.0,-90.0},
    {261.4765625,-90.0},
    {267.447265625,-90.0},
    {270.201171875,-90.0},
    {272.955078125,-90.0},
    {279.283203125,-90.0},
    {281.99609375,-90.0},
    {285.658203125,-90.0},
    {289.6484375,-90.0},
    {295.9765625,-90.0},
    {305.5625,-90.0},
    {308.275390625,-90.0},
    {315.658203125,-90.0},
    {321.40625,-90.0},
    {325.58984375,-90.0},
    {328.34375,-90.0}
};

static void printMatrix(const char *label, CGAffineTransform matrix) {
    fprintf(stderr, "%s=[%g,%g,%g,%g,%g,%g]\n", label,
            matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
}

static void measure(const char *label, const uint8_t *pixels, bool copy, bool zero, bool multiply, bool nativeSide) {
    size_t ink = 0;
    unsigned minAlpha = 255;
    int minX = W, minY = H, maxX = -1, maxY = -1;
    for (int y = 0; y < H; ++y) {
        for (int x = 0; x < W; ++x) {
            const uint8_t *p = pixels + 4 * (y * W + x);
            if (p[3] < minAlpha) minAlpha = p[3];
            if (multiply) assert(p[0] <= pixels[0] + 1);
            if (abs((int)p[0] - pixels[0]) <= 10 &&
                abs((int)p[1] - pixels[1]) <= 10 &&
                abs((int)p[2] - pixels[2]) <= 10)
                continue;
            ++ink;
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
        }
    }
    fprintf(stderr, "%s ink=%zu bbox=[%d,%d,%d,%d]\n", label, ink, minX, minY, maxX, maxY);
    fprintf(stderr, "MIN_ALPHA=%u\n", minAlpha);
    assert(copy ? minAlpha >= 128 && minAlpha < 255 : minAlpha == 255);
    if (zero) {
        assert(ink == 0);
        return;
    }
    assert(ink > 20);
    assert(minX >= 72 && minX <= 80);
    assert(maxX >= 140 && maxX < 165);
    if (nativeSide) {
        assert(minY >= 12 && minY <= 14);
        assert(maxY >= 20 && maxY <= 22);
    }
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        assert(argc == 3 || argc == 4 || argc == 5);
        bool nativeSide = argc == 5;
        if (nativeSide) assert(strcmp(argv[4], "native-side") == 0);
        NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        assert(data != nil);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData((CFDataRef)data);
        CGFontRef graphics = CGFontCreateWithDataProvider(provider);
        assert(graphics != NULL && CGFontGetNumberOfGlyphs(graphics) == EXPECTED_GLYPH_COUNT);
        CTFontRef font = CTFontCreateWithGraphicsFont(graphics, 12, NULL, NULL);
        assert(font != NULL);

        uint8_t *pixels = calloc(W * H, 4);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, W, H, 8, W * 4, rgb,
                                                     kCGImageAlphaPremultipliedLast);
        assert(context != NULL);
        CGContextSetRGBFillColor(context, 0.25, 0.25, 0.25, 1);
        CGContextFillRect(context, CGRectMake(0, 0, W, H));
        const char *mode = argc >= 4 ? argv[3] : "white";
        bool half = strcmp(mode, "half") == 0;
        bool copy = strcmp(mode, "copy-half") == 0;
        bool global = strcmp(mode, "global-half") == 0;
        bool zero = strcmp(mode, "zero") == 0;
        bool multiply = strcmp(mode, "multiply") == 0;
        assert(half || copy || global || zero || multiply || strcmp(mode, "white") == 0);
        CGContextSetBlendMode(context, copy ? kCGBlendModeCopy :
                               (multiply ? kCGBlendModeMultiply : kCGBlendModeNormal));
        CGContextSetAlpha(context, global ? 0.5 : 1);
        CGContextSetRGBFillColor(context, 1, multiply ? 0 : 1, multiply ? 0 : 1,
                                 zero ? 0 : (half || copy ? 0.5 : 1));
        CGContextSetTextMatrix(context, CGAffineTransformIdentity);
        CGContextConcatCTM(context, CGAffineTransformMake(1, 0, 0, -1, -182, -78));
        printMatrix("USER_CTM", CGContextGetCTM(context));
        printMatrix("TEXT_MATRIX", CGContextGetTextMatrix(context));
        printMatrix("FONT_MATRIX", CTFontGetMatrix(font));
        CTFontDrawGlyphs(font, glyphs, positions, sizeof(glyphs) / sizeof(*glyphs), context);
        printMatrix("AFTER_TEXT_MATRIX", CGContextGetTextMatrix(context));
        FILE *file = fopen(argv[2], "wb");
        assert(file != NULL);
        assert(fwrite(pixels, 1, W * H * 4, file) == W * H * 4);
        assert(fclose(file) == 0);
        measure("DIRECT_TILE", pixels, copy, zero, multiply, nativeSide);

        CGContextRelease(context);
        CGColorSpaceRelease(rgb);
        CFRelease(font);
        CGFontRelease(graphics);
        CGDataProviderRelease(provider);
        free(pixels);
        fprintf(stderr, "GLYPH PAINT PASS\n");
    }
    return 0;
}
