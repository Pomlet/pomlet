#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned failures;
static void check(BOOL ok, const char *message) {
    if (!ok) { fprintf(stderr, "FAIL %s\n", message); failures++; }
}
static void expectColor(NSColor *color, CGFloat expected, CGFloat expectedAlpha) {
    CGFloat red=0, green=0, blue=0, alpha=0;
    [[color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]
        getRed:&red green:&green blue:&blue alpha:&alpha];
    check(fabs(red-expected)<.001 && fabs(green-expected)<.001 &&
          fabs(blue-expected)<.001 && fabs(alpha-expectedAlpha)<.001,
          "components track current appearance");
    unsigned char pixel[4]={0};
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef context=CGBitmapContextCreate(pixel,1,1,8,4,space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
    [color setFill];
    CGContextFillRect(context,CGRectMake(0,0,1,1));
    [NSGraphicsContext restoreGraphicsState];
    check(abs(pixel[0]-(int)round(expected*expectedAlpha*255))<=1 &&
          abs(pixel[3]-(int)round(expectedAlpha*255))<=1,
          "drawing tracks current appearance");
    CGContextRelease(context);
    CGColorSpaceRelease(space);
}
static void checkSystemLabelColor(void) {
    NSColor *color=[[NSColor labelColor] retain];
    NSColor *copy=[color copy];
    NSColor *half=[[color colorWithAlphaComponent:.5] retain];
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
        expectColor(color,0,216.0/255);
        expectColor(copy,0,216.0/255);
        expectColor(half,0,.5);
        [[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] performAsCurrentDrawingAppearance:^{
            expectColor(color,1,216.0/255);
            expectColor(copy,1,216.0/255);
            expectColor(half,1,.5);
        }];
        expectColor(color,0,216.0/255);
        expectColor(copy,0,216.0/255);
        expectColor(half,0,.5);
    }];
    [half release];
    [copy release];
    [color release];
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    __block unsigned calls=0;
    NSColor *color=[NSColor colorWithName:@"org.pomlet.provider-regression"
        dynamicProvider:^NSColor *(NSAppearance *appearance) {
            calls++;
            NSString *best=[appearance bestMatchFromAppearancesWithNames:
                @[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]];
            return [NSColor colorWithSRGBRed:[best isEqual:NSAppearanceNameDarkAqua]?.8:.2
                green:[best isEqual:NSAppearanceNameDarkAqua]?.8:.2
                blue:[best isEqual:NSAppearanceNameDarkAqua]?.8:.2 alpha:1];
        }];
    NSColor *half=[color colorWithAlphaComponent:.5];
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
        expectColor(color,.2,1);
        [[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] performAsCurrentDrawingAppearance:^{
            expectColor(color,.8,1);
            expectColor(half,.8,.5);
        }];
        expectColor(color,.2,1);
    }];
    checkSystemLabelColor();
    printf("%s dynamic-provider-and-label components-pixels alpha nested-restore calls=%u failures=%u\n",
        failures?"FAIL":"PASS",calls,failures);
    return failures?1:0;
} }
