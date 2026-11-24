#import <AppKit/AppKit.h>
#include "X11WindowPixels.h"
#include <stdio.h>

@interface ButtonBackground : NSView
@end
@implementation ButtonBackground
- (void)drawRect:(NSRect)rect
{
    [[NSColor colorWithCalibratedRed:0.2 green:0.4 blue:0.6 alpha:1] set];
    NSRectFill(rect);
}
@end

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 128, 48)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        ButtonBackground *background = [[ButtonBackground alloc] initWithFrame:NSMakeRect(0, 0, 128, 48)];
        window.contentView = background;
        NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(16, 8, 96, 32)];
        [button setButtonType:NSButtonTypeMomentaryPushIn];
        button.bezelStyle = NSBezelStyleRounded;
        button.title = @"Save";
        [background addSubview:button];
        [window makeKeyAndOrderFront:nil];
        for (NSControlSize size = NSControlSizeRegular; size <= NSControlSizeSmall; ++size) {
            button.controlSize = size;
            [background setNeedsDisplay:YES];
            [background display];
            uint32_t pixels[128 * 48];
            X11WindowReadRGB(window, 128, 48, pixels);
            unsigned white = 0, ink = 0;
            for (unsigned y = 8; y < 40; ++y) {
                for (unsigned x = 16; x < 112; ++x) {
                    uint32_t pixel = pixels[y * 128 + x];
                    if (pixel == 0xffffff)
                        ++white;
                    if ((pixel >> 16) < 80 && ((pixel >> 8) & 255) < 80 && (pixel & 255) < 80)
                        ++ink;
                }
            }
            printf("ROUNDED BUTTON size=%lu white=%u ink=%u\n", (unsigned long)size, white, ink);
            assert(white > 100 && ink > 5);
        }
        [window close];
        [button release];
        [background release];
        [window release];
        puts("ROUNDED BUTTON PIXELS PASS regular+small");
    }
}
