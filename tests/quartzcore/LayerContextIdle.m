#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <stdio.h>

// Owned private API. The test context avoids all native surfaces and GL calls.
@interface CALayerContext : NSObject
- (void)setVisible:(BOOL)visible;
- (void)setLayer:(CALayer *)layer;
- (void)startTimerIfNeeded;
- (void)invalidate;
- (void)render;
- (void)flush;
@end

static unsigned destroyed;
@interface RecordingContext : CALayerContext {
@public
    unsigned renders;
    BOOL mutateDuringRender;
    CALayer *testLayer;
    CARenderer *animationClock;
}
@end
@implementation RecordingContext
- (void)render {
    renders++;
    [animationClock beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
    if (mutateDuringRender) {
        mutateDuringRender=NO;
        testLayer.opacity=0.75;
    }
}
- (void)flush {}
- (void)dealloc {
    destroyed++;
    animationClock.layer=nil;
    [animationClock release];
    [super dealloc];
}
@end

static void settle(void) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.12]];
}
static void checkFrames(RecordingContext *context, unsigned previous, unsigned count) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:2];
    while (context->renders<previous+count && [deadline timeIntervalSinceNow]>0)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    settle();
    fprintf(stderr,"FRAMES previous=%u now=%u expectedDelta=%u\n",previous,context->renders,count);
    assert(context->renders==previous+count);
    previous=context->renders;
    settle();
    assert(context->renders==previous);
}
int main(void) {
    NSAutoreleasePool *pool=[NSAutoreleasePool new];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CALayer *root=[CALayer new];
    RecordingContext *context=[RecordingContext new];
    context->testLayer=root;
    // This clock samples animation epochs without creating a GL context.
    context->animationClock=[CARenderer new];
    context->animationClock.layer=root;
    [context setVisible:YES];
    [context setLayer:root];
    [context startTimerIfNeeded];
    checkFrames(context,0,1);

    unsigned before=context->renders;
    root.position=CGPointMake(4,6);
    root.bounds=CGRectMake(0,0,30,20);
    root.opacity=0.5;
    checkFrames(context,before,1);

    before=context->renders;
    root.position=root.position;
    root.bounds=root.bounds;
    root.opacity=root.opacity;
    checkFrames(context,before,0);

    before=context->renders;
    CGColorRef color=CGColorCreateGenericRGB(1,0,0,1);
    root.backgroundColor=color;
    CGColorRelease(color);
    assert(!root.needsDisplay);
    checkFrames(context,before,1);

    before=context->renders;
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap=CGBitmapContextCreate(NULL,2,2,8,8,space,kCGImageAlphaPremultipliedLast);
    CGImageRef image=CGBitmapContextCreateImage(bitmap);
    root.contents=(id)image;
    CGImageRelease(image);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    checkFrames(context,before,1);

    CALayer *child=[CALayer new];
    before=context->renders;
    [root addSublayer:child];
    checkFrames(context,before,1);
    before=context->renders;
    child.cornerRadius=4;
    child.borderWidth=2;
    child.hidden=YES;
    checkFrames(context,before,1);

    before=context->renders;
    CAShapeLayer *shape=[CAShapeLayer layer];
    [root addSublayer:shape];
    checkFrames(context,before,1);
    before=context->renders;
    CGPathRef path=CGPathCreateWithRect(CGRectMake(0,0,10,10),NULL);
    shape.path=path;
    CGPathRelease(path);
    checkFrames(context,before,1);
    assert(!shape.needsDisplay);

    before=context->renders;
    [child removeFromSuperlayer];
    checkFrames(context,before,1);
    before=context->renders;
    child.opacity=0.1;
    checkFrames(context,before,0);

    before=context->renders;
    context->mutateDuringRender=YES;
    [context startTimerIfNeeded];
    checkFrames(context,before,2);

    before=context->renders;
    [context setVisible:NO];
    root.opacity=0.25;
    [context startTimerIfNeeded];
    checkFrames(context,before,0);
    [context setVisible:YES];
    checkFrames(context,before,1);

    CABasicAnimation *animation=[CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue=@0;
    animation.toValue=@1;
    animation.duration=0.035;
    before=context->renders;
    [root addSublayer:child];
    [child addAnimation:animation forKey:@"opacity"];
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:2];
    while (child.animationKeys.count!=0 && [deadline timeIntervalSinceNow]>0)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    settle();
    assert(context->renders>before);
    assert(child.animationKeys.count==0);
    before=context->renders;
    settle();
    assert(context->renders==before);

    [context setLayer:nil];
    [context release];
    [child release];
    [root release];
    [CATransaction commit];
    [pool drain];
    assert(destroyed==1);
    puts("PASS layer context idle, mutation coalescing, visibility, callback damage, animation completion and lifetime");
}
