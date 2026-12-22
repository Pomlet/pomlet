#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            @autoreleasepool {
                NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(32, 24)];
                [image lockFocus];
                [[NSColor redColor] setFill];
                NSRectFill(NSMakeRect(0, 0, 32, 24));
                [image unlockFocus];
                NSData *data = [image TIFFRepresentation];
                assert(data.length > 0);
                NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithData:data];
                assert(bitmap && bitmap.pixelsWide == 32 && bitmap.pixelsHigh == 24);
                unsigned char pixel[4] = {0};
                CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
                CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space,
                    (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
                assert(context);
                CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), bitmap.CGImage);
                assert(pixel[0] >= 254 && pixel[1] == 0 && pixel[2] == 0 && pixel[3] >= 254);
                CGContextRelease(context);
                CGColorSpaceRelease(space);
                [bitmap release];
                [image release];
            }
            dispatch_semaphore_signal(done);
        });
        // Deliberately keep the main thread out of its run loop, as an application does
        // while synchronously waiting for background image work to finish.
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0) {
            fputs("BACKGROUND IMAGE FOCUS FAIL main-thread dependency\n", stderr);
            _exit(31);
        }
        dispatch_release(done);
        puts("BACKGROUND IMAGE FOCUS PASS drawing and TIFF pixels while main thread waits");
    }
}
