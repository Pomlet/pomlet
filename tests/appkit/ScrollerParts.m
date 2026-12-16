#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SCROLLER FAIL %s\n", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        alarm(30);
        [NSApplication sharedApplication];

        for (int horizontal = 0; horizontal < 2; horizontal++) {
            NSRect bounds = horizontal ? NSMakeRect(0, 0, 80, 16)
                                       : NSMakeRect(0, 0, 16, 80);
            NSScroller *scroller = [[NSScroller alloc] initWithFrame:bounds];
            [scroller setEnabled:YES];
            [scroller setArrowsPosition:NSScrollerArrowsNone];
            [scroller setKnobProportion:0.5];
            [scroller setFloatValue:0.5];
            check([scroller floatValue] == 0.5, "float setter updates thumb position");

            NSRect knob = [scroller rectForPart:NSScrollerKnob];
            check(!NSIsEmptyRect(knob), "SDK knob identifier returns a thumb");
            check([scroller testPart:NSMakePoint(NSMidX(knob), NSMidY(knob))]
                    == NSScrollerKnob, "thumb hit returns SDK identifier");

            NSScrollerPart pages[] = {NSScrollerDecrementPage, NSScrollerIncrementPage};
            for (int i = 0; i < 2; i++) {
                NSRect page = [scroller rectForPart:pages[i]];
                check(!NSIsEmptyRect(page), "page geometry exists");
                check([scroller testPart:NSMakePoint(NSMidX(page), NSMidY(page))]
                        == pages[i], "page hit returns SDK identifier");
            }

            NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
                    initWithBitmapDataPlanes:NULL pixelsWide:80 pixelsHigh:80
                    bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                    colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:320 bitsPerPixel:32];
            for (int light = 0; light < 2; light++) {
                [scroller setKnobStyle:light ? NSScrollerKnobStyleLight : NSScrollerKnobStyleDark];
                [NSGraphicsContext saveGraphicsState];
                [NSGraphicsContext setCurrentContext:
                        [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap]];
                [(light ? [NSColor blackColor] : [NSColor whiteColor]) setFill];
                NSRectFill(NSMakeRect(0, 0, 80, 80));
                [scroller drawKnob];
                [NSGraphicsContext restoreGraphicsState];

                unsigned char *center = bitmap.bitmapData
                        + (bitmap.pixelsHigh - 1 - (NSInteger)NSMidY(knob)) * bitmap.bytesPerRow
                        + (NSInteger)NSMidX(knob) * 4;
                printf("SCROLLER drawing horizontal=%d light=%d center=%u,%u,%u,%u\n",
                        horizontal, light, center[0], center[1], center[2], center[3]);
                check(light ? center[0] > 64 : center[0] < 204,
                        "thumb contrasts with background");
                check(NSEqualRects(knob, [scroller rectForPart:NSScrollerKnob]),
                        "appearance preserves hit geometry");
            }
            [bitmap release];

            // arrowsPosition has had no effect since 10.7 (SDK deprecation); macOS 10.14.4 scrollers have no
            // line arrows (cocotron tests/appkit-scroller-parts.m).
            [scroller setArrowsPosition:NSScrollerArrowsMaxEnd];
            NSScrollerPart arrows[] = {NSScrollerDecrementLine, NSScrollerIncrementLine};
            for (int i = 0; i < 2; i++)
                check(NSIsEmptyRect([scroller rectForPart:arrows[i]]), "no line arrows for any arrows position");
            check(NSEqualRects(knob, [scroller rectForPart:NSScrollerKnob]), "arrows position keeps the knob");
            [scroller release];
        }
        puts("SCROLLER PASS SDK parts, hit testing, light/dark drawing, both orientations");
    }
    return 0;
}
