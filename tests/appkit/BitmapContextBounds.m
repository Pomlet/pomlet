#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        const size_t sizes[][2] = {{0, 1}, {1, 0}, {SIZE_MAX, 2}, {32768, 16384}};
        for (unsigned i = 0; i < sizeof(sizes) / sizeof(sizes[0]); i++) {
            CGContextRef context = CGBitmapContextCreate(NULL, sizes[i][0], sizes[i][1],
                8, 0, space, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Host);
            if (context) {
                fprintf(stderr, "Invalid bitmap accepted: %zu x %zu\n", sizes[i][0], sizes[i][1]);
                CGContextRelease(context);
                return 1;
            }
        }
        CGContextRef context = CGBitmapContextCreate(NULL, 17, 9, 8, 0, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Host);
        assert(context && CGBitmapContextGetWidth(context) == 17 && CGBitmapContextGetHeight(context) == 9);
        assert(CGBitmapContextGetData(context));
        CGContextRelease(context);
        CGColorSpaceRelease(space);

        NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 10)];
        [view setWantsLayer:YES];
        [view lockFocus];
        [view unlockFocus];
        [view setFrameSize:NSMakeSize(17, 9)];
        [view lockFocus];
        [view unlockFocus];
        [view release];

        space = CGColorSpaceCreateDeviceGray();
        context = CGBitmapContextCreate(NULL, 17, 9, 8, 0, space, kCGImageAlphaNone);
        assert(context && CGBitmapContextGetBytesPerRow(context) == 17);
        unsigned char *pixels = CGBitmapContextGetData(context);
        for (unsigned i = 0; i < 17 * 9; i++)
            assert(pixels[i] == 0);
        CGContextRelease(context);
        CGColorSpaceRelease(space);
    }
    puts("BITMAP BOUNDS PASS empty, overflow, allocation limit and valid context");
}
