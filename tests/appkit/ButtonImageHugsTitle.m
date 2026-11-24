#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

@interface HugsCell : NSButtonCell {
@public
    NSRect imageFrame;
    NSRect titleFrame;
}
@end
@implementation HugsCell
- (void)drawImage:(NSImage *)image withFrame:(NSRect)frame inView:(NSView *)view {
    imageFrame = frame;
}
- (NSRect)drawTitle:(NSAttributedString *)title withFrame:(NSRect)frame inView:(NSView *)view {
    titleFrame = frame;
    return frame;
}
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "BUTTON HUGS FAIL %s\n", message);
        exit(25);
    }
}
static BOOL near(CGFloat a, CGFloat b) { return fabs(a - b) < 0.01; }

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 200, 70)];
        check([button respondsToSelector:@selector(setImageHugsTitle:)], "layout API exists");
        check(!button.imageHugsTitle, "default keeps image at bezel edge");
        HugsCell *cell = [HugsCell new];
        [button setCell:cell];
        cell.bordered = NO;
        cell.title = @"Hello";
        cell.font = [NSFont systemFontOfSize:13];
        button.image = [[[NSImage alloc] initWithSize:NSMakeSize(12, 10)] autorelease];
        NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL pixelsWide:240 pixelsHigh:100
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:960 bitsPerPixel:32];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap]];
        NSRect frame = NSMakeRect(10, 10, 200, 70);
        NSCellImagePosition positions[] = {NSImageLeft, NSImageRight, NSImageLeading, NSImageTrailing};
        NSTextAlignment alignments[] = {NSTextAlignmentLeft, NSTextAlignmentCenter, NSTextAlignmentRight};
        for (int a = 0; a < 3; a++) {
            cell.alignment = alignments[a];
            for (int p = 0; p < 4; p++) {
                button.imagePosition = positions[p];
                button.imageHugsTitle = NO;
                NSSize size = cell.cellSize;
                [cell drawInteriorWithFrame:frame inView:button];
                NSRect separateTitle = cell->titleFrame;
                button.imageHugsTitle = YES;
                check(button.imageHugsTitle, "enabled layout is retained");
                check(NSEqualSizes(size, cell.cellSize), "hugging preserves intrinsic content size");
                [cell drawInteriorWithFrame:frame inView:button];
                BOOL left = positions[p] == NSImageLeft || positions[p] == NSImageLeading;
                check(near(left ? NSMaxX(cell->imageFrame) + 2 : NSMaxX(cell->titleFrame) + 2,
                           left ? NSMinX(cell->titleFrame) : NSMinX(cell->imageFrame)), "image is adjacent to title");
                CGFloat low = MIN(NSMinX(cell->imageFrame), NSMinX(cell->titleFrame));
                CGFloat high = MAX(NSMaxX(cell->imageFrame), NSMaxX(cell->titleFrame));
                check(near(a == 0 ? low : a == 1 ? (low + high) / 2 : high,
                           a == 0 ? NSMinX(frame) : a == 1 ? NSMidX(frame) : NSMaxX(frame)),
                      "combined image/title group follows alignment");
                check(cell->titleFrame.size.width < separateTitle.size.width, "hugging uses measured title width");
                button.imageHugsTitle = NO;
                [cell drawInteriorWithFrame:frame inView:button];
                check(NSEqualRects(separateTitle, cell->titleFrame), "disabling restores separate layout");
            }
        }
        cell.alignment = NSTextAlignmentCenter;
        for (int above = 0; above < 2; above++) {
            button.imagePosition = above ? NSImageAbove : NSImageBelow;
            button.imageHugsTitle = YES;
            [cell drawInteriorWithFrame:frame inView:button];
            BOOL imageAtTop = above != button.isFlipped;
            check(near(imageAtTop ? NSMaxY(cell->titleFrame) : NSMaxY(cell->imageFrame),
                       imageAtTop ? NSMinY(cell->imageFrame) : NSMinY(cell->titleFrame)), "vertical image/title adjacency");
            CGFloat low = MIN(NSMinY(cell->imageFrame), NSMinY(cell->titleFrame));
            CGFloat high = MAX(NSMaxY(cell->imageFrame), NSMaxY(cell->titleFrame));
            check(fabs((low + high) / 2 - NSMidY(frame)) <= 0.5, "vertical group is centered");
        }
        button.imagePosition = NSImageOverlaps;
        button.imageHugsTitle = NO;
        [cell drawInteriorWithFrame:frame inView:button];
        NSRect overlapImage = cell->imageFrame, overlapTitle = cell->titleFrame;
        button.imageHugsTitle = YES;
        [cell drawInteriorWithFrame:frame inView:button];
        check(NSEqualRects(overlapImage, cell->imageFrame) && NSEqualRects(overlapTitle, cell->titleFrame),
              "overlapping content is unaffected");
        [NSGraphicsContext restoreGraphicsState];
        [bitmap release];
        [cell release];
        [button release];
        puts("BUTTON HUGS PASS alignment, adjacency, intrinsic size, restoring, vertical and overlap");
    }
    return 0;
}
