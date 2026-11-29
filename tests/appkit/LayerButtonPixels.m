// a borderless, layer-backed button that paints its background in -updateLayer
// still draws its title over it, as on macOS. Microsoft AutoUpdate's notice button is built this way.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

@interface FilledButton : NSButton
@end
@implementation FilledButton
- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    self.bezelStyle = NSBezelStyleRegularSquare;
    self.bordered = NO;
    self.wantsLayer = YES;
    return self;
}
- (void)updateLayer {
    self.layer.masksToBounds = YES;
    self.layer.cornerRadius = 4;
    self.layer.backgroundColor = [[NSColor blueColor] CGColor];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        unsigned char pixels[160 * 48 * 4];
        memset(pixels, 0, sizeof(pixels));
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef cg = CGBitmapContextCreate(pixels, 160, 48, 8, 160 * 4, rgb,
                (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
        CGColorSpaceRelease(rgb);
        NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 160, 48)];
        FilledButton *button = [[FilledButton alloc] initWithFrame:NSMakeRect(8, 8, 144, 32)];
        NSDictionary *attributes = @{NSForegroundColorAttributeName: [NSColor whiteColor],
                                     NSFontAttributeName: [NSFont labelFontOfSize:20]};
        button.attributedTitle = [[NSAttributedString alloc] initWithString:@"MMMM" attributes:attributes];
        [root addSubview:button];
        [root displayRectIgnoringOpacity:root.bounds
                               inContext:[NSGraphicsContext graphicsContextWithCGContext:cg flipped:NO]];
        unsigned blue = 0, white = 0;
        for (unsigned i = 0; i < 160 * 48; i++) {
            unsigned char *p = pixels + i * 4;
            blue += p[0] < 40 && p[1] < 40 && p[2] > 200;
            white += p[0] > 200 && p[1] > 200 && p[2] > 200;
        }
        printf("LAYER BUTTON blue=%u white=%u\n", blue, white);
        if (blue < 3000 || white < 40) {
            puts("LAYER BUTTON PIXELS FAIL");
            return 21;
        }
        puts("LAYER BUTTON PIXELS PASS");
    }
    return 0;
}
