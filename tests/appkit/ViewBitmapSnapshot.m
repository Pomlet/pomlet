#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface SnapshotPattern : NSView
@property BOOL snapshotFlipped;
@end
@implementation SnapshotPattern
- (BOOL)isFlipped { return _snapshotFlipped; }
- (void)drawRect:(NSRect)dirty {
    assert(NSGraphicsContext.currentContext.isFlipped == self.isFlipped);
    [[NSColor blueColor] setFill];
    NSRectFill(NSMakeRect(10, 10, 20, 10));

    [[NSColor redColor] setFill];
    NSRectFill(NSMakeRect(10, 20, 20, 10));
}
@end

@interface SnapshotChild : NSView
@end
@implementation SnapshotChild
- (void)drawRect:(NSRect)dirty {
    [[NSColor greenColor] setFill];
    NSRectFill(self.bounds);
}
@end

@interface SnapshotScaleWindow : NSWindow
@end
@implementation SnapshotScaleWindow
- (CGFloat)backingScaleFactor { return 2; }
@end

static void checkPixel(NSBitmapImageRep *bitmap, unsigned x, unsigned y, unsigned channel) {
    unsigned char *p = bitmap.bitmapData + y * bitmap.bytesPerRow + x * 4;
    assert(p[channel] >= 254 && p[3] >= 254);
    for (unsigned c = 0; c < 3; ++c)
        if (c != channel) assert(p[c] <= 1);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (unsigned scale = 1; scale <= 2; ++scale) {
            for (unsigned flip = 0; flip < 2; ++flip) {
                SnapshotPattern *view = [[SnapshotPattern alloc] initWithFrame:NSMakeRect(7, 9, 40, 40)];
                view.snapshotFlipped = flip;
                NSWindow *window = nil;
                if (scale == 2) {
                    window = [[SnapshotScaleWindow alloc] initWithContentRect:NSMakeRect(0, 0, 40, 40)
                        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
                    window.releasedWhenClosed = NO;
                    window.contentView = view;
                }
                SnapshotChild *child = [[SnapshotChild alloc] initWithFrame:NSMakeRect(20, 20, 5, 5)];
                [view addSubview:child];
                [child release];
                NSRect before = view.frame;
                NSRect crop = NSMakeRect(10, 10, 20, 20);
                NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:crop];
                assert(bitmap && bitmap.pixelsWide == 20 * scale && bitmap.pixelsHigh == 20 * scale);
                assert(NSEqualSizes(bitmap.size, crop.size));
                NSGraphicsContext *previous = NSGraphicsContext.currentContext;
                [view cacheDisplayInRect:crop toBitmapImageRep:bitmap];
                assert(NSGraphicsContext.currentContext == previous);
                assert(NSEqualRects(before, view.frame));
                checkPixel(bitmap, 5 * scale, 2 * scale, flip ? 2 : 0);
                checkPixel(bitmap, 5 * scale, 17 * scale, flip ? 0 : 2);
                checkPixel(bitmap, 12 * scale, (flip ? 12 : 7) * scale, 1);
                assert([view bitmapImageRepForCachingDisplayInRect:NSZeroRect] == nil);
                [window close];
                [window release];
                [view release];
            }
        }
        puts("VIEW BITMAP SNAPSHOT PASS crop, children, backing scale, orientation and state");
    }
}
