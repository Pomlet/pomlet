// A layer's contentsCenter splits its contents into nine parts when the layer is drawn in software (renderInContext:,
// as layer-backed views are composited): the corners keep their size, the edges stretch along their length and the
// centre both ways. The contents are a 6x6 image with 2-pixel red corners, green edges and a blue centre, stretched
// to 30x20 with the middle third as the centre.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

enum { SIDE = 6, CAP = 2, W = 30, H = 20, SURFACE = 32 };

static const uint32_t red = 0xffff0000, green = 0xff00ff00, blue = 0xff0000ff, grey = 0xff808080;

static uint32_t surface[SURFACE * H];
static int failures;

// The design is symmetric and the surface is as high as the layer, so the row order of the bitmap does not matter.
static void expect(int x, int y, uint32_t want, const char *what) {
    uint32_t got = surface[y * SURFACE + x];
    if (got != want) {
        fprintf(stderr, "FAIL %s at %d,%d: %08x, want %08x\n", what, x, y, got, want);
        failures++;
    }
}

int main(void) {
    @autoreleasepool {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        uint32_t source[SIDE * SIDE];
        for (int y = 0; y < SIDE; y++) {
            for (int x = 0; x < SIDE; x++) {
                int edgesX = x < CAP || x >= SIDE - CAP, edgesY = y < CAP || y >= SIDE - CAP;
                source[y * SIDE + x] = edgesX && edgesY ? red : edgesX || edgesY ? green : blue;
            }
        }
        CGContextRef imageContext = CGBitmapContextCreate(source, SIDE, SIDE, 8, SIDE * 4, space,
                                                          kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGImageRef image = CGBitmapContextCreateImage(imageContext);

        CALayer *layer = [CALayer layer];
        layer.anchorPoint = CGPointZero;
        layer.bounds = CGRectMake(0, 0, W, H);
        layer.position = CGPointZero;
        layer.contents = (id) image;
        layer.magnificationFilter = kCAFilterNearest;
        layer.contentsCenter = CGRectMake((CGFloat) CAP / SIDE, (CGFloat) CAP / SIDE, (CGFloat) (SIDE - 2 * CAP) / SIDE,
                                          (CGFloat) (SIDE - 2 * CAP) / SIDE);

        for (int i = 0; i < SURFACE * H; i++)
            surface[i] = grey;
        CGContextRef context = CGBitmapContextCreate(surface, SURFACE, H, 8, SURFACE * 4, space,
                                                     kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        [layer renderInContext: context];

        expect(1, 1, red, "corner");
        expect(W - 1, H - 1, red, "corner");
        expect(3, 1, green, "edge along x beyond the corner");
        expect(W - 4, H - 2, green, "edge along x beyond the corner");
        expect(1, 4, green, "edge along y beyond the corner");
        expect(W - 2, H - 5, green, "edge along y beyond the corner");
        expect(W / 2, H / 2, blue, "centre");
        expect(W - 3, H - 3, blue, "centre up to the corners");
        expect(W - 3, 2, blue, "centre up to the corners");
        expect(W + 1, H / 2, grey, "outside the layer");
        if (failures != 0)
            return 1;
        printf("PASS\n");
    }
    return 0;
}
