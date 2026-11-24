#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SIDE 32
static unsigned char pixels[SIDE * SIDE * 4];
static int draws;
@interface DrawingLayer : CALayer @end
@implementation DrawingLayer
- (void)drawInContext:(CGContextRef)context {
    draws++;
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, self.bounds);
}
@end
static void require(BOOL condition, const char *message) {
    if (!condition) { fprintf(stderr, "LAYER RENDER FAIL %s\n", message); exit(21); }
}
static CGColorRef color(CGFloat r, CGFloat g, CGFloat b) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat values[] = {r, g, b, 1};
    CGColorRef result = CGColorCreate(space, values);
    CGColorSpaceRelease(space);
    return result;
}
static CALayer *layer(CGRect bounds, CGPoint position, CGColorRef background) {
    CALayer *result = [CALayer layer];
    result.bounds = bounds;
    result.anchorPoint = CGPointZero;
    result.position = position;
    result.backgroundColor = background;
    require(!result.needsDisplay, "background changes do not redraw contents");
    return result;
}
static void pixel(CGContextRef context, int x, int y, int r, int g, int b, int a, const char *message) {
    // Bitmap row orientation differs between CG implementations. A reference
    // fill locates this user-space point without assuming a byte row order.
    unsigned char reference[SIDE * SIDE * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef ref = CGBitmapContextCreate(reference, SIDE, SIDE, 8, SIDE * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGContextSetRGBFillColor(ref, 1, 1, 1, 1);
    CGContextFillRect(ref, CGRectMake(x, y, 1, 1));
    int index = -1;
    for (int i = 0; i < SIDE * SIDE; i++) if (reference[i * 4 + 3]) { index = i * 4; break; }
    require(index >= 0, "reference pixel");
    int expected[] = {r,g,b,a};
    for (int component = 0; component < 4; component++) {
        if (abs((int)pixels[index + component] - expected[component]) > 2) {
            fprintf(stderr,"%s at %d,%d got %u,%u,%u,%u expected %d,%d,%d,%d\n",message,x,y,
                    pixels[index],pixels[index+1],pixels[index+2],pixels[index+3],r,g,b,a);
            require(NO, message);
        }
    }
    CGContextRelease(ref); CGColorSpaceRelease(space);
}
int main(void) { @autoreleasepool {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorRef green = color(0,1,0), blue = color(0,0,1), red = color(1,0,0);
    CALayer *root = layer(CGRectMake(3,4,16,16), CGPointMake(100,100), green);
    root.affineTransform = CGAffineTransformMakeScale(2,2);
    CALayer *child = layer(CGRectMake(0,0,4,4), CGPointMake(1,1), blue);
    [root addSublayer:child];
    [root renderInContext:context];
    pixel(context, 10,10,0,255,0,255,"root bounds");
    pixel(context, 2,2,0,0,255,255,"child independent of root placement");
    pixel(context, 25,25,0,0,0,0,"root transform ignored");
    puts("LAYER RENDER PASS root geometry and overflow");

    memset(pixels,0,sizeof(pixels)); root.masksToBounds = YES;
    [root renderInContext:context];
    pixel(context,2,2,0,0,0,0,"bounds clip");
    pixel(context,4,4,0,0,255,255,"intersection preserved");
    puts("LAYER RENDER PASS bounds clipping");

    memset(pixels,0,sizeof(pixels)); root.bounds = CGRectMake(0,0,16,16); root.opacity = .5;
    [root renderInContext:context];
    pixel(context,10,10,0,128,0,128,"parent opacity");
    pixel(context,2,2,0,0,128,128,"subtree group opacity");
    puts("LAYER RENDER PASS opacity group");

    memset(pixels,0,sizeof(pixels)); root.opacity = 1; root.masksToBounds = NO;
    child.position = CGPointMake(8,8); child.affineTransform = CGAffineTransformMakeScale(2,1);
    [root renderInContext:context];
    pixel(context,14,9,0,0,255,255,"child affine scale");
    pixel(context,14,14,0,255,0,255,"child affine extent");
    puts("LAYER RENDER PASS affine transform");

    memset(pixels,0,sizeof(pixels)); root.sublayers = nil; root.cornerRadius = 6;
    root.borderWidth = 2; root.borderColor = red;
    [root renderInContext:context];
    pixel(context,0,0,0,0,0,0,"rounded corner");
    pixel(context,8,0,255,0,0,255,"inside border");
    pixel(context,8,8,0,255,0,255,"background within border");
    puts("LAYER RENDER PASS rounded border");

    memset(pixels,0,sizeof(pixels)); root = layer(CGRectMake(0,0,16,0), CGPointZero, green);
    [root renderInContext:context];
    int count=0; for (int i=0;i<SIDE*SIDE;i++) if(pixels[i*4+3]) count++;
    require(count==0,"zero-height layer paints nothing");
    puts("LAYER RENDER PASS zero height");

    memset(pixels,0,sizeof(pixels));
    root = layer(CGRectMake(0,0,16,16), CGPointZero, green);
    root.geometryFlipped = YES;
    child = layer(CGRectMake(0,0,8,8), CGPointMake(4,4), blue);
    child.geometryFlipped = YES;
    CALayer *grandchild = layer(CGRectMake(0,0,2,2), CGPointMake(1,1), red);
    [child addSublayer:grandchild]; [root addSublayer:child];
    [root renderInContext:context];
    pixel(context,6,10,255,0,0,255,"nonroot geometry flipped");
    pixel(context,6,6,0,0,255,255,"root geometry flipped ignored");
    puts("LAYER RENDER PASS geometry flipping");

    memset(pixels,0,sizeof(pixels));
    root.geometryFlipped = NO; child.geometryFlipped = NO;
    root.sublayerTransform = CATransform3DMakeTranslation(3,2,0);
    [root renderInContext:context];
    pixel(context,8,7,255,0,0,255,"sublayer transform");
    pixel(context,5,5,0,255,0,255,"sublayer transform vacated position");
    puts("LAYER RENDER PASS sublayer transform");

    unsigned char imagePixels[4*4*4] = {0};
    CGContextRef imageContext = CGBitmapContextCreate(imagePixels,4,4,8,16,space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGContextSetRGBFillColor(imageContext,1,0,0,1);
    CGContextFillRect(imageContext,CGRectMake(0,0,4,2));
    CGContextSetRGBFillColor(imageContext,0,0,1,1);
    CGContextFillRect(imageContext,CGRectMake(0,2,4,2));
    CGImageRef image=CGBitmapContextCreateImage(imageContext);
    memset(pixels,0,sizeof(pixels));
    root=layer(CGRectMake(0,0,16,16),CGPointZero,NULL);
    root.contents=(id)image;
    [root renderInContext:context];
    pixel(context,8,2,255,0,0,255,"image lower half");
    pixel(context,8,13,0,0,255,255,"image upper half");
    puts("LAYER RENDER PASS image orientation");
    CGImageRelease(image); CGContextRelease(imageContext);

    memset(pixels,0,sizeof(pixels));
    CGContextSaveGState(context);
    CGContextTranslateCTM(context,2,3);
    CGContextClipToRect(context,CGRectMake(0,0,4,4));
    CGAffineTransform before=CGContextGetCTM(context);
    CGRect beforeClip=CGContextGetClipBoundingBox(context);
    [root renderInContext:context];
    require(CGAffineTransformEqualToTransform(before,CGContextGetCTM(context)),"CTM preserved");
    require(CGRectEqualToRect(beforeClip,CGContextGetClipBoundingBox(context)),"clip preserved");
    CGContextRestoreGState(context);
    puts("LAYER RENDER PASS caller state preserved");

    DrawingLayer *drawing = [DrawingLayer layer]; drawing.bounds = CGRectMake(0,0,8,8);
    [drawing setNeedsDisplay]; draws=0; [drawing renderInContext:context];
    require(draws == 1 && drawing.contents != nil,"dirty display once");
    [drawing renderInContext:context]; require(draws == 1,"clean display not repeated");
    puts("LAYER RENDER PASS display lifecycle");
    CGColorRelease(green);CGColorRelease(blue);CGColorRelease(red);
    CGContextRelease(context); CGColorSpaceRelease(space);
} return 0; }
