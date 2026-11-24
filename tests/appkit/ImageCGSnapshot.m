#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "IMAGE CG SNAPSHOT FAIL %s\n", message);
        exit(27);
    }
}
static void checkRed(CGImageRef image) {
    check(image != NULL, "snapshot exists");
    unsigned char pixel[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), image);
    check(pixel[0] > 250 && pixel[1] < 3 && pixel[2] < 3 && pixel[3] > 250,
            "snapshot contains image pixels");
    CGContextRelease(context);
    CGColorSpaceRelease(space);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSImage *drawing = [NSImage imageWithSize:NSMakeSize(8, 8) flipped:NO drawingHandler:^BOOL(NSRect rect) {
            [[NSColor redColor] setFill];
            NSRectFill(rect);
            return YES;
        }];
        check([drawing respondsToSelector:@selector(CGImageForProposedRect:context:hints:)], "standard CGImage API exists");
        CGImageRef snapshot = [drawing CGImageForProposedRect:NULL context:nil hints:nil];
        checkRed(snapshot);
        NSImage *bitmap = [[[NSImage alloc] initWithCGImage:snapshot size:NSMakeSize(8, 8)] autorelease];
        NSRect proposed = NSMakeRect(3, 5, 16, 16);
        checkRed([bitmap CGImageForProposedRect:&proposed context:nil hints:nil]);
        checkRed([drawing CGImageForProposedRect:&proposed context:nil hints:nil]);
        checkRed([drawing CGImageForProposedRect:NULL context:nil hints:nil]);
        NSImage *empty = [[[NSImage alloc] initWithSize:NSMakeSize(8, 8)] autorelease];
        check([empty CGImageForProposedRect:NULL context:nil hints:nil] == NULL,
                "image without a representation has no snapshot");
        puts("IMAGE CG SNAPSHOT PASS bitmap, drawing handler, optional hints, repeated sizes, empty image");
    }
    return 0;
}
