// A transparent label keeps the pixels of one drawing while the area next to it redraws,
// as on an application's first-run screen, where "? Sign in" turned bold: an animation below it repainted the text
// again without erasing it first. Two animations redraw together, a spinner above the label and one that
// overlaps its last 0.4 points, so the area being displayed covers the label while only a sliver of it is
// redrawn. As in SwiftUI, an unflipped container holds a flipped one with the label.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface WhiteView : NSView
@end
@implementation WhiteView
- (BOOL)isOpaque { return YES; }
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)rect {
    [[NSColor whiteColor] setFill];
    NSRectFill(rect);
}
@end

@interface FlippedView : NSView
@end
@implementation FlippedView
- (BOOL)isFlipped { return YES; }
@end

// Paints the area it is asked to, as an animation does every frame.
@interface Animation : NSView
@end
@implementation Animation
- (void)drawRect:(NSRect)rect {
    [[NSColor colorWithCalibratedRed:1 green:0 blue:0 alpha:0.02] setFill];
    NSRectFillUsingOperation(rect, NSCompositingOperationSourceOver);
}
@end

static unsigned char *capture(NSWindow *window, size_t *width, size_t *height) {
    CGImageRef image = CGBitmapContextCreateImage(window.graphicsContext.CGContext);
    *width = CGImageGetWidth(image);
    *height = CGImageGetHeight(image);
    unsigned char *pixels = calloc(*width * *height, 4);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels, *width, *height, 8, *width * 4, space,
            kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(bitmap, CGRectMake(0, 0, *width, *height), image);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    CGImageRelease(image);
    return pixels;
}

static void spin(NSTimeInterval seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([until timeIntervalSinceNow] > 0) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]
                                               inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event)
            [NSApp sendEvent:event];
        [NSApp updateWindows];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 120)
                styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        WhiteView *root = [[[WhiteView alloc] initWithFrame:NSMakeRect(0, 0, 400, 120)] autorelease];
        window.contentView = root;

        NSView *container = [[[NSView alloc] initWithFrame:NSMakeRect(20, 20, 360, 38)] autorelease];
        FlippedView *row = [[[FlippedView alloc] initWithFrame:NSMakeRect(0, 20, 360, 18)] autorelease];
        NSTextField *label = [NSTextField labelWithString:@"Already have a subscription? Sign in"];
        label.font = [NSFont systemFontOfSize:15];
        label.textColor = [NSColor blueColor];
        [label sizeToFit];
        [label setFrameOrigin:NSZeroPoint];
        [row addSubview:label];
        [container addSubview:row];
        [root addSubview:container];
        Animation *spinner = [[[Animation alloc] initWithFrame:NSMakeRect(220, 0, 16, 16)] autorelease];
        Animation *animation = [[[Animation alloc] initWithFrame:NSMakeRect(220, 37.6, 170, 31)] autorelease];
        [root addSubview:spinner];
        [root addSubview:animation];

        [window orderFront:nil];
        [window display];
        size_t width, height;
        unsigned char *before = capture(window, &width, &height);

        for (int i = 0; i < 20; i++) {
            [spinner setNeedsDisplay:YES];
            [animation setNeedsDisplay:YES];
            spin(0.02);
        }
        unsigned char *after = capture(window, &width, &height);

        // Only the animations' own pixels may change.
        NSRect animationRect = [animation convertRect:animation.bounds toView:nil];
        NSRect spinnerRect = [spinner convertRect:spinner.bounds toView:nil];
        unsigned changed = 0;
        for (size_t y = 0; y < height; y++)
            for (size_t x = 0; x < width; x++) {
                NSPoint point = NSMakePoint(x + 0.5, height - y - 0.5);
                if (NSPointInRect(point, NSInsetRect(animationRect, -1, -1)) ||
                    NSPointInRect(point, NSInsetRect(spinnerRect, -1, -1)))
                    continue;
                if (memcmp(before + (y * width + x) * 4, after + (y * width + x) * 4, 4))
                    changed++;
            }
        printf("changed=%u\n", changed);
        if (changed) {
            printf("REPEATED REDRAW ERASES FAIL pixels outside the animations changed\n");
            return 1;
        }
        printf("REPEATED REDRAW ERASES PASS\n");
    }
    return 0;
}
