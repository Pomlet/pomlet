#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static void check(BOOL ok, const char *why) {
    if (!ok) {
        fprintf(stderr, "FAIL %s\n", why);
        exit(1);
    }
}
@interface Lifetime : NSObject
@end
static int destroyed;
@implementation Lifetime
- (void)dealloc {
    destroyed++;
    [super dealloc];
}
@end
static void bitmapControl(void) {
    unsigned char source[4] = {0, 0, 255, 255};
    unsigned char *planes[] = {source};
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:planes
                                                                    pixelsWide:1
                                                                    pixelsHigh:1
                                                                 bitsPerSample:8
                                                               samplesPerPixel:4
                                                                      hasAlpha:YES
                                                                      isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace
                                                                   bytesPerRow:4
                                                                  bitsPerPixel:32];
    NSBitmapImageRep *destination =
        [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                pixelsWide:1
                                                pixelsHigh:1
                                             bitsPerSample:8
                                           samplesPerPixel:4
                                                  hasAlpha:YES
                                                  isPlanar:NO
                                            colorSpaceName:NSDeviceRGBColorSpace
                                               bytesPerRow:4
                                              bitsPerPixel:32];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(1, 1)];
    [image addRepresentation:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext
        setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:destination]];
    [image drawInRect:NSMakeRect(0, 0, 1, 1)];
    unsigned char *pixel = [destination bitmapData];
    check(pixel[2] > 240 && pixel[3] > 240, "ordinary bitmap image still draws");
    [NSGraphicsContext restoreGraphicsState];
    [image release];
    [destination release];
    [rep release];
}

int main(int argc, char **argv) {
    if (argc > 1) {
        if (argc != 2 || strcmp(argv[1], "bitmap-control") != 0)
            return 2;
        NSAutoreleasePool *pool = [NSAutoreleasePool new];
        bitmapControl();
        [pool drain];
        puts("PASS ordinary bitmap image control");
        return 0;
    }

    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    __block int calls = 0;
    __block BOOL succeed = NO;
    __block NSRect observed;
    Lifetime *token = [Lifetime new];
    NSImage *image = [[NSImage imageWithSize:NSMakeSize(8, 8)
                                     flipped:NO
                              drawingHandler:^BOOL(NSRect rect) {
                                (void)[token description];
                                calls++;
                                observed = rect;
                                if (succeed) {
                                    [[NSColor redColor] setFill];
                                    NSRectFill(rect);
                                }
                                return succeed;
                              }] retain];
    [token release];
    check(calls == 0, "handler runs only on draw");
    check(destroyed == 0, "copied block retains capture");
    NSImageRep *rep = [[image representations] objectAtIndex:0];
    NSBitmapImageRep *bitmap =
        [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                pixelsWide:16
                                                pixelsHigh:16
                                             bitsPerSample:8
                                           samplesPerPixel:4
                                                  hasAlpha:YES
                                                  isPlanar:NO
                                            colorSpaceName:NSDeviceRGBColorSpace
                                               bytesPerRow:64
                                              bitsPerPixel:32];
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    check(![image drawRepresentation:rep inRect:NSMakeRect(0, 0, 8, 8)],
          "NO propagates through representation");
    check(calls == 1 && NSEqualRects(observed, NSMakeRect(0, 0, 8, 8)), "intrinsic callback rect");
    [image drawInRect:NSMakeRect(0, 0, 8, 8)];
    check([[image representations] count] == 1, "NO does not cache blank");
    NSDictionary *screen = @{NSDeviceIsScreen : @YES};
    // A failed cache falls back to the drawing representation (upstream 38ca19ccb); the old nil
    // had no native evidence.
    check([image bestRepresentationForDevice:screen] == rep,
          "failed screen representation falls back to the drawing representation");
    check([[image representations] count] == 1, "failed screen cache removed");
    succeed = YES;
    [image setCacheMode:NSImageCacheNever];
    [image drawInRect:NSMakeRect(0, 0, 8, 8)];
    int previous = calls;
    [image drawInRect:NSMakeRect(0, 0, 16, 16)];
    check(calls == previous + 1, "noncached contexts redraw handler");
    check([[image representations] count] == 1, "cacheNever leaves only live representation");
    unsigned char *pixel = [bitmap bitmapData];
    check(pixel[0] > 240 && pixel[3] > 240, "handler pixels present");
    __block int flippedCalls = 0;
    NSImage *flipped =
        [NSImage imageWithSize:NSMakeSize(8, 8)
                       flipped:YES
                drawingHandler:^BOOL(NSRect rect) {
                  check([[NSGraphicsContext currentContext] isFlipped], "flipped handler context");
                  check(NSEqualRects(rect, NSMakeRect(0, 0, 8, 8)), "flipped intrinsic rect");
                  flippedCalls++;
                  return YES;
                }];
    [flipped drawInRect:NSMakeRect(0, 0, 8, 8)
               fromRect:NSZeroRect
              operation:NSCompositingOperationSourceOver
               fraction:1
         respectFlipped:YES
                  hints:nil];
    [flipped drawInRect:NSMakeRect(0, 0, 16, 16)
               fromRect:NSZeroRect
              operation:NSCompositingOperationSourceOver
               fraction:1
         respectFlipped:NO
                  hints:nil];
    check(flippedCalls == 2, "full drawing API invokes flipped handler in both calls");
    [NSGraphicsContext restoreGraphicsState];
    [bitmap release];
    [image release];
    [pool drain];
    check(destroyed == 1, "capture released with image");
    puts("PASS deferred handler, BOOL failure, draw rect, cacheNever, pixels, captured-object "
         "lifetime");
    return 0;
}
