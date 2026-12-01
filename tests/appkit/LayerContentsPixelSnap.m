// Layer contents within a pixel of their own size, as a view's backing store of fractional bounds is, are
// rendered on whole pixels at that size: each pixel of the image lands as it is, not blended with its neighbours.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

enum { W = 10, H = 4, SURFACE = 24 };

int main(void) {
    @autoreleasepool {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        uint32_t source[W * H];
        for (int i = 0; i < W * H; i++)
            source[i] = (i % W) % 2 ? 0xffffffff : 0xff000000;
        CGContextRef imageContext = CGBitmapContextCreate(source, W, H, 8, W * 4, space,
                                                          kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGImageRef image = CGBitmapContextCreateImage(imageContext);

        CALayer *layer = [CALayer layer];
        layer.anchorPoint = CGPointZero;
        layer.bounds = CGRectMake(0, 0, W + 0.4, H + 0.3);
        layer.position = CGPointMake(3.5, 2.4);
        layer.contents = (id) image;

        uint32_t surface[SURFACE * SURFACE];
        for (int i = 0; i < SURFACE * SURFACE; i++)
            surface[i] = 0xff0000ff;
        CGContextRef context = CGBitmapContextCreate(surface, SURFACE, SURFACE, 8, SURFACE * 4, space,
                                                     kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        [layer renderInContext: context];

        int black = 0, white = 0, other = 0;
        for (int i = 0; i < SURFACE * SURFACE; i++) {
            if (surface[i] == 0xff000000)
                black++;
            else if (surface[i] == 0xffffffff)
                white++;
            else if (surface[i] != 0xff0000ff)
                other++;
        }
        if (black != W * H / 2 || white != W * H / 2 || other != 0) {
            fprintf(stderr, "FAIL black %d white %d blended %d, want %d %d 0\n", black, white, other, W * H / 2,
                    W * H / 2);
            return 1;
        }
        printf("PASS\n");
    }
    return 0;
}
