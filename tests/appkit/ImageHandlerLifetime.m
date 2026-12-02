#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void checkPixels(NSImage *image, BOOL green) {
    unsigned char pixels[16 * 16 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels, 16, 16, 8, 16 * 4,
        space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(bitmap != NULL);
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithCGContext:bitmap flipped:NO];
    assert(context != nil);

    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    [image drawInRect:NSMakeRect(0, 0, 16, 16)
        fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1
        respectFlipped:NO hints:nil];
    [NSGraphicsContext restoreGraphicsState];

    int colored = 0;
    int transparent = 0;
    for (int y = 0; y < 16; y++) {
        for (int x = 0; x < 16; x++) {
            unsigned char *pixel = pixels + (y * 16 + x) * 4;
            if (x < 8) {
                assert(pixel[3] == 255);
                assert(pixel[green ? 1 : 0] == 255);
                assert(pixel[green ? 0 : 1] == 0 && pixel[2] == 0);
                colored++;
            } else {
                assert(pixel[3] == 0);
                transparent++;
            }
        }
    }
    assert(colored == 128 && transparent == 128);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
}

static void runWorker(void) {
    assert(![NSThread isMainThread]);
    for (int iteration = 0; iteration < 16; iteration++) {
        if (iteration == 0) {
            puts("CHECK worker creates drawing-handler image");
            fflush(stdout);
        }
        NSImage *input;
        @autoreleasepool {
            input = [[NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO
                drawingHandler:^BOOL(NSRect rect) {
                    [[NSColor redColor] setFill];
                    NSRectFill(NSMakeRect(0, 0, 8, 16));
                    return YES;
                }] retain];
            assert(input != nil);
        }

        if (iteration == 0) {
            puts("CHECK retained input survived creator pool");
            fflush(stdout);
        }

        // Retained input survives its creator pool and remains owned during recoloring.
        @autoreleasepool {
            checkPixels(input, NO);
        }
        if (iteration == 0) {
            puts("CHECK input pixels passed; worker recolors image");
            fflush(stdout);
        }
        NSImage *recolored;
        @autoreleasepool {
            recolored = [[NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO
                drawingHandler:^BOOL(NSRect rect) {
                    [input drawInRect:rect fromRect:NSZeroRect
                        operation:NSCompositingOperationCopy fraction:1
                        respectFlipped:NO hints:nil];
                    [[NSColor greenColor] setFill];
                    NSRectFillUsingOperation(rect, NSCompositingOperationSourceAtop);
                    return YES;
                }] retain];
            assert(recolored != nil);
        }

        @autoreleasepool {
            checkPixels(recolored, YES);
        }
        [recolored release];
        [input release];
    }
    puts("PASS worker NSImage drawing/recoloring after pool drains: 16 fresh masked pixel checks");
    fflush(stdout);
}

int main(void) {
    @autoreleasepool {
        if (getenv("POMLET_IMAGE_INITIALIZE_APP") != NULL) {
            [NSApplication sharedApplication];
        }
        dispatch_semaphore_t finished = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            @autoreleasepool {
                runWorker();
            }
            dispatch_semaphore_signal(finished);
        });
        if (getenv("POMLET_IMAGE_PUMP_MAIN") != NULL) {
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:30];
            BOOL completed = NO;
            while ([deadline timeIntervalSinceNow] > 0) {
                if (dispatch_semaphore_wait(finished, DISPATCH_TIME_NOW) == 0) {
                    completed = YES;
                    break;
                }
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                    beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
            }
            assert(completed);
        } else {
            assert(dispatch_semaphore_wait(finished,
                dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) == 0);
        }
        dispatch_release(finished);
    }
    return 0;
}
