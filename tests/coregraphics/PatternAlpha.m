#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

struct PatternInfo { unsigned draws, releases; BOOL fidelity, colored; CGFloat coverage; };

static void drawPattern(void *raw, CGContextRef context) {
    struct PatternInfo *info = raw;
    info->draws++;
    if (info->fidelity) CGContextSetAlpha(context, info->coverage);
    if (!info->fidelity || info->colored) CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 1, 2));
    if (!info->fidelity || info->colored) CGContextSetRGBFillColor(context, 0, 1, 0, 1);
    CGContextFillRect(context, CGRectMake(1, 0, 1, 2));
}

static void releasePattern(void *raw) { ((struct PatternInfo *)raw)->releases++; }

static void paint(CGColorRef color, unsigned char *pixels) {
    memset(pixels, 0, 8 * 8 * 4);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 8, 8, 8, 8 * 4, rgb,
                                                kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetFillColorWithColor(context, color);
    CGContextFillRect(context, CGRectMake(0, 0, 8, 8));
    CGContextRelease(context);
    CGColorSpaceRelease(rgb);
}

static void patternCase(BOOL renderOnly) {
    struct PatternInfo info = {0, 0};
    CGPatternCallbacks callbacks = {0, drawPattern, releasePattern};
    CGPatternRef pattern = CGPatternCreate(&info, CGRectMake(0, 0, 2, 2),
            CGAffineTransformIdentity, 2, 2, kCGPatternTilingConstantSpacing,
            YES, &callbacks);
    assert(pattern);
    CGColorSpaceRef space = CGColorSpaceCreatePattern(NULL);
    assert(space);
    CGFloat initial[] = {0.75};
    CGFloat replacement[] = {0.5};
    CGColorRef original = CGColorCreateWithPattern(space, pattern, initial);
    assert(original);
    size_t count = CGColorGetNumberOfComponents(original);
    fprintf(stderr, "PATTERN SOURCE components=%zu expected=1\n", count);
    assert(count == 1);
    CGColorRef copied = CGColorCreateCopyWithAlpha(original, 0.5);
    CGColorRef reference = CGColorCreateWithPattern(space, pattern, replacement);
    assert(copied && reference);
    if (!renderOnly) {
        fprintf(stderr, "PATTERN COPY original=%p copied=%p\n",
                (void *)CGColorGetPattern(original), (void *)CGColorGetPattern(copied));
        assert(CGColorGetPattern(copied) == pattern);
        assert(CGColorGetColorSpace(copied) == CGColorGetColorSpace(original));
        assert(CGColorGetNumberOfComponents(copied) == count);
        const CGFloat *values = CGColorGetComponents(copied);
        for (size_t index = 0; index < count; ++index)
            assert(values[index] == replacement[index]);
        assert(CGColorGetAlpha(copied) == 0.5 && CGColorGetAlpha(original) == 0.75);
    }

    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    unsigned char referencePixels[256], copiedPixels[256];
    paint(reference, referencePixels);
    unsigned before = info.draws;
    paint(copied, copiedPixels);
    unsigned copiedDraws = info.draws - before;
    unsigned different = 0, nonzero = 0;
    for (unsigned index = 0; index < sizeof(copiedPixels); ++index) {
        different += referencePixels[index] != copiedPixels[index];
        nonzero += copiedPixels[index] != 0;
    }
    fprintf(stderr, "PATTERN PIXELS copied-callbacks=%u different=%u nonzero=%u\n", copiedDraws, different, nonzero);
    assert(copiedDraws > 0 && different == 0 && nonzero > 0);
    [pool drain];
    CGColorRelease(reference);
    CGColorRelease(original);
    CGColorSpaceRelease(space);
    CGPatternRelease(pattern);
    assert(info.releases == 0);
    CGColorRef secondCopy = CGColorCreateCopyWithAlpha(copied, 0.25);
    assert(secondCopy && CGColorGetPattern(secondCopy) == CGColorGetPattern(copied));
    assert(CGColorGetAlpha(secondCopy) == 0.25);
    CGColorRelease(copied);
    assert(info.releases == 0);
    CGColorRelease(secondCopy);
    assert(info.releases == 1);
    puts("PATTERN ALPHA COPY PASS components alpha callback-pixels retained-pattern final-release");
}

static void solidCase(void) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    const CGFloat values[] = {0.2, 0.4, 0.8, 0.75};
    const CGFloat replacement[] = {0.2, 0.4, 0.8, 0.5};
    CGColorRef original = CGColorCreate(rgb, values);
    CGColorRef copied = CGColorCreateCopyWithAlpha(original, 0.5);
    CGColorRef reference = CGColorCreate(rgb, replacement);
    assert(copied && CGColorGetPattern(copied) == NULL);
    assert(CGColorGetNumberOfComponents(copied) == 4);
    for (size_t index = 0; index < 4; ++index) assert(CGColorGetComponents(copied)[index] == replacement[index]);
    assert(CGColorGetAlpha(original) == 0.75);
    unsigned char actual[256], expected[256];
    paint(copied, actual); paint(reference, expected);
    assert(memcmp(actual, expected, sizeof(actual)) == 0);
    CGColorRelease(original); CGColorRelease(copied); CGColorRelease(reference); CGColorSpaceRelease(rgb);
    puts("SOLID ALPHA COPY PASS components alpha nil-pattern unchanged-pixels");
}

static void fidelityCase(int model, BOOL floating, CGFloat alpha, CGFloat coverage) {
    BOOL colored = model == 0;
    struct PatternInfo info = {0, 0, YES, colored, coverage};
    CGPatternCallbacks callbacks = {0, drawPattern, releasePattern};
    CGPatternRef pattern = CGPatternCreate(&info, CGRectMake(0, 0, 2, 2),
            CGAffineTransformIdentity, 2, 2, kCGPatternTilingConstantSpacing,
            colored, &callbacks);
    CGColorSpaceRef base = model == 1 ? CGColorSpaceCreateDeviceRGB()
            : model == 2 ? CGColorSpaceCreateDeviceGray()
            : model == 3 ? CGColorSpaceCreateDeviceCMYK() : NULL;
    CGColorSpaceRef space = CGColorSpaceCreatePattern(base);
    if (base) CGColorSpaceRelease(base);
    const size_t counts[] = {0, 3, 1, 4};
    assert(CGColorSpaceGetNumberOfComponents(space) == counts[model]);
    CGFloat components[5] = {0};
    CGFloat expectedRGB[3] = {0.25, 0.5, 0.75};
    if (model == 1) { components[0]=0.25; components[1]=0.5; components[2]=0.75; }
    if (model == 2) { components[0]=0.5; expectedRGB[0]=expectedRGB[1]=expectedRGB[2]=0.5; }
    if (model == 3) {
        components[0]=0.75; components[1]=0.5; components[2]=0.25; components[3]=0.5;
        expectedRGB[0]=0.125; expectedRGB[1]=0.25; expectedRGB[2]=0.375;
    }
    components[counts[model]] = 0.75;
    CGColorRef original = CGColorCreateWithPattern(space, pattern, components);
    CGColorRef copy = CGColorCreateCopyWithAlpha(original, alpha);
    assert(copy && CGColorGetPattern(copy) == pattern);
    assert(CGColorGetNumberOfComponents(copy) == counts[model]+1);
    for (size_t i=0; i<counts[model]; ++i) assert(CGColorGetComponents(copy)[i]==components[i]);
    assert(CGColorGetAlpha(copy)==alpha && CGColorGetAlpha(original)==0.75);
    CGColorRelease(original); CGColorSpaceRelease(space); CGPatternRelease(pattern);
    assert(info.releases == 0);

    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    unsigned char bytes[256] = {0};
    void *data = bytes;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGBitmapInfo flags = (CGBitmapInfo)kCGImageAlphaPremultipliedLast;

    CGContextRef context = CGBitmapContextCreate(data, 8, 8, 8, 32, rgb, flags);
    assert(context);
    if (floating) CGContextSetBlendMode(context, kCGBlendModeSourceOut);
    CGContextSetFillColorWithColor(context, copy);
    CGContextFillRect(context, CGRectMake(0, 0, 8, 8));
    CGContextRelease(context); CGColorSpaceRelease(rgb);
    assert(info.draws > 0);
    CGFloat effectiveAlpha = alpha * coverage;
    for (unsigned y=0; y<8; ++y) {
        for (unsigned x=0; x<8; ++x) {
            unsigned offset = (y*8+x)*4;
            for (unsigned channel=0; channel<4; ++channel) {
                CGFloat tint = channel == 3 ? 1 : colored
                        ? ((channel == 0 && x%2==0) || (channel == 1 && x%2==1) ? 1 : 0)
                        : expectedRGB[channel];
                CGFloat expected = tint * effectiveAlpha;
                CGFloat actual = bytes[offset+channel]/255.0;
                if (fabs(actual-expected) > 2.0/255.0) {
                    fprintf(stderr,"FIDELITY MISMATCH model=%d float-span=%d alpha=%g coverage=%g x=%u y=%u channel=%u actual=%g expected=%g\n", model,floating,alpha,coverage,x,y,channel,actual,expected);
                    assert(0);
                }
            }
        }
    }
    [pool drain];
    CGColorRelease(copy);
    assert(info.releases == 1);
    fprintf(stderr,"FIDELITY PASS model=%d float-span=%d alpha=%g coverage=%g components pixels callback ownership\n",model,floating,alpha,coverage);
}

static void allFidelity(BOOL floating) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    for (int model=0; model<4; ++model)
        for (int alpha=0; alpha<=2; ++alpha)
            for (int coverage=0; coverage<=2; ++coverage)
                fidelityCase(model, floating, alpha*0.5, coverage*0.5);
    [pool drain];
    puts("PATTERN FIDELITY PASS colored RGB gray CMYK alpha callback-coverage pixels ownership");
}

int main(int argc, char **argv) {
    assert(argc == 2);
    @autoreleasepool {
        if (strcmp(argv[1], "fidelity8") == 0) allFidelity(NO);
        else if (strcmp(argv[1], "fidelity32") == 0) allFidelity(YES);
        else if (strcmp(argv[1], "solid") == 0) solidCase();
        else { assert(strcmp(argv[1], "colored") == 0 || strcmp(argv[1], "render") == 0); patternCase(strcmp(argv[1], "render") == 0); }
    }
    return 0;
}
