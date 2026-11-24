#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>

@interface CALayerContext : NSObject
- (id)initWithDisplayTarget:(id)target;
- (void)setLayer:(CALayer *)layer;
- (void)setVisible:(BOOL)visible;
- (void)renderInContext:(CGContextRef)context atTime:(CFTimeInterval)time;
- (void *)glContext;
@end

static unsigned targetDestroyed;
@interface DisplayTarget : NSObject {
@public
    unsigned calls;
}
@end
@implementation DisplayTarget
- (void)layerContextNeedsDisplay:(CALayerContext *)context { calls++; }
- (void)dealloc { targetDestroyed++; [super dealloc]; }
@end

@interface AnimationSource : NSObject <CALayerDelegate> {
@public
    unsigned layouts, displays;
}
@end
@implementation AnimationSource
- (void)layoutSublayersOfLayer:(CALayer *)layer { layouts++; }
- (void)displayLayer:(CALayer *)layer {
    displays++;
    layer.contents=nil;
    CABasicAnimation *animation=[CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue=@0;
    animation.toValue=@1;
    animation.duration=2;
    animation.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [layer addAnimation:animation forKey:@"opacity"];
}
@end

static void settle(void) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.12]];
}
static void checkColor(unsigned char *pixels, unsigned x, unsigned red, unsigned blue) {
    unsigned char *pixel=pixels+(4*32+x)*4;
    fprintf(stderr,"PIXEL x=%u rgba=%u,%u,%u,%u expected=%u,0,%u\n",x,pixel[0],pixel[1],pixel[2],pixel[3],red,blue);
    assert(abs((int)pixel[0]-(int)red)<=1 && pixel[1]==0 && abs((int)pixel[2]-(int)blue)<=1);
}
int main(void) {
    NSAutoreleasePool *pool=[NSAutoreleasePool new];
    NSHashTable *weakContext=[[NSHashTable weakObjectsHashTable] retain];
    NSAutoreleasePool *lifetimePool=[NSAutoreleasePool new];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    Class contextClass=NSClassFromString(@"CALayerContext");
    assert([contextClass instancesRespondToSelector:@selector(initWithDisplayTarget:)]);
    DisplayTarget *target=[DisplayTarget new];
    CALayerContext *context=[[contextClass alloc] initWithDisplayTarget:target];
    assert(context && context.glContext==NULL);
    [weakContext addObject:context];

    CALayer *root=[CALayer new];
    root.bounds=CGRectMake(0,0,32,16);
    CGColorRef blue=CGColorCreateGenericRGB(0,0,1,1);
    root.backgroundColor=blue;
    CGColorRelease(blue);
    [context setLayer:root];
    settle();
    assert(target->calls==1);
    settle();
    assert(target->calls==1);
    [context setVisible:NO];

    CALayer *child=[CALayer layer];
    child.anchorPoint=CGPointZero;
    child.bounds=CGRectMake(0,0,8,16);
    child.position=CGPointMake(12,0);
    CGColorRef red=CGColorCreateGenericRGB(1,0,0,1);
    child.backgroundColor=red;
    CGColorRelease(red);
    [root addSublayer:child];
    for (NSString *key in @[@"position",@"opacity"]) {
        CABasicAnimation *animation=[CABasicAnimation animationWithKeyPath:key];
        animation.fromValue=[key isEqualToString:@"position"] ? [NSValue valueWithPoint:NSMakePoint(0,0)] : @0;
        animation.toValue=[key isEqualToString:@"position"] ? [NSValue valueWithPoint:NSMakePoint(12,0)] : @1;
        animation.beginTime=50;
        animation.duration=2;
        animation.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
        [child addAnimation:animation forKey:key];
    }
    unsigned char pixels[32*16*4]={0};
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap=CGBitmapContextCreate(pixels,32,16,8,32*4,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    assert(bitmap);
    [context renderInContext:bitmap atTime:51];
    checkColor(pixels,2,0,255);
    checkColor(pixels,8,128,128);
    checkColor(pixels,18,0,255);
    assert(child.position.x==12 && child.opacity==1);

    CGContextClearRect(bitmap,CGRectMake(0,0,32,16));
    [root renderInContext:bitmap];
    checkColor(pixels,8,0,255);
    checkColor(pixels,14,255,0);

    [child removeFromSuperlayer];
    AnimationSource *source=[AnimationSource new];
    root.delegate=source;
    [root setNeedsLayout];
    [root setNeedsDisplay];
    CGContextClearRect(bitmap,CGRectMake(0,0,32,16));
    [context renderInContext:bitmap atTime:100];
    assert(source->layouts==1 && source->displays==1);
    assert([root animationForKey:@"opacity"].beginTime==100);
    assert(pixels[(4*32+8)*4+3]==0);
    [context renderInContext:bitmap atTime:102.1];
    assert(root.animationKeys.count==0 && source->displays==1);
    checkColor(pixels,8,0,255);
    root.delegate=nil;
    [source release];

    [context setVisible:YES];
    unsigned before=target->calls;
    settle();
    assert(target->calls==before+1);
    settle();
    assert(target->calls==before+1);
    root.opacity=0.75;
    [context renderInContext:bitmap atTime:103];
    settle();
    assert(target->calls==before+1);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    [target release];
    assert(targetDestroyed==1);
    root.opacity=0.5;
    settle();
    [context setLayer:nil];
    [context release];
    [root release];
    [CATransaction commit];
    [lifetimePool drain];
    assert(weakContext.anyObject==nil);
    [weakContext release];
    [pool drain];
    puts("PASS software layer context: blending, presentation sampling, model isolation, preparation, idle scheduling and weak owner lifetime");
}
