#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>
@interface FillView : NSView
@end
@implementation FillView
- (void)drawRect:(NSRect)rect {
    [[NSColor colorWithCalibratedRed:1 green:0 blue:0 alpha:0.5] setFill];
    NSRectFillUsingOperation([self bounds],NSCompositeSourceOver);
}
@end
int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    unsigned char pixels[16 * 8 * 4]; memset(pixels,0,sizeof(pixels));
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef cg = CGBitmapContextCreate(pixels,16,8,8,64,rgb,kCGImageAlphaPremultipliedLast);
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithGraphicsPort:cg flipped:NO];
    NSGraphicsContext *before = [NSGraphicsContext currentContext];
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0,0,16,8)];
    FillView *child = [[FillView alloc] initWithFrame:NSMakeRect(4,2,8,4)];
    [root addSubview:child];
    [root displayRectIgnoringOpacity:[root bounds] inContext:context];
    assert([NSGraphicsContext currentContext] == before);
    for (unsigned y = 0; y < 8; y++) {
        for (unsigned x = 0; x < 16; x++) {
            unsigned alpha = pixels[y*64+x*4+3];
            if(x>=4 && x<12 && y>=2 && y<6) assert(alpha>=127 && alpha<=128);
            else assert(alpha==0);
        }
    }
    [child setAlphaValue:0.5]; memset(pixels,0,sizeof(pixels));
    [root displayRectIgnoringOpacity:[root bounds] inContext:context];
    fprintf(stderr,"view opacity alpha=%u expected64\n",pixels[3*64+6*4+3]);
    assert(pixels[3*64+6*4+3] >= 63 && pixels[3*64+6*4+3] <= 64);
    unsigned char maskPixel[] = {0,0,0,128};
    CGContextRef maskContext = CGBitmapContextCreate(maskPixel,1,1,8,4,rgb,kCGImageAlphaPremultipliedLast);
    CGImageRef mask = CGBitmapContextCreateImage(maskContext);
    CGContextSaveGState(cg);
    CGContextClipToMask(cg,CGRectMake(0,0,16,8),mask);
    memset(pixels,0,sizeof(pixels));
    [root displayRectIgnoringOpacity:[root bounds] inContext:context];
    unsigned nestedAlpha = pixels[3*64+6*4+3];
    fprintf(stderr,"nested fractional clip + view opacity alpha=%u expected32\n",nestedAlpha);
    assert(nestedAlpha >=31 && nestedAlpha<=33);
    CGContextRestoreGState(cg);
    CGImageRelease(mask); CGContextRelease(maskContext);
    [child setAlphaValue:1];
    [child setHidden:YES]; memset(pixels,0,sizeof(pixels));
    [root displayRectIgnoringOpacity:[root bounds] inContext:context];
    for(unsigned i=0;i<sizeof(pixels);i++) assert(pixels[i]==0);
    [child release]; [root release]; CGContextRelease(cg); CGColorSpaceRelease(rgb);
    puts("ViewOffscreenPixels PASS"); [pool drain]; return 0;
}
