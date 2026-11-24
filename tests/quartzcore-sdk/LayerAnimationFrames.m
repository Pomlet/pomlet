#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>
#import <objc/runtime.h>
#include <unistd.h>

@interface CALayerContext : NSObject
@property(readonly) CGLContextObj glContext;
- initWithFrame:(CGRect)frame;
- (void)setLayer:(CALayer *)layer;
- (void)render;
- (void)timer:(NSTimer *)timer;
- (void)invalidate;
@end

@interface CARenderer (PreparedFrameTest)
- (void)_darlingRenderPreparedLayerTree;
- (void)_darlingRenderPreparedLayerTreeAtTime:(CFTimeInterval)frameTime;
@end

static void Require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "ANIMATION FRAME FAIL %s\n", message);
        exit(21);
    }
}

@interface FrameRenderer : CARenderer
@property(retain) NSMutableArray *events;
@property unsigned begins;
@property unsigned ends;
@property BOOL exactTime;
@property BOOL throwDraw;
@property CFTimeInterval frameTime;
@end
@implementation FrameRenderer
- (void)beginFrameAtTime:(CFTimeInterval)time timeStamp:(CVTimeStamp *)stamp {
    self.begins++;
    self.frameTime = time;
    [self.events addObject:@"begin"];
    [super beginFrameAtTime:time timeStamp:stamp];
}
- (void)_darlingRenderPreparedLayerTree {
    [self.events addObject:@"legacy-draw"];
    [super _darlingRenderPreparedLayerTree];
}
- (void)_darlingRenderPreparedLayerTreeAtTime:(CFTimeInterval)time {
    [self.events addObject:@"draw"];
    if (self.exactTime)
        Require(time == self.frameTime, "begin and draw share one frame time");
    if (self.throwDraw)
        [NSException raise:@"FrameDrawTest" format:@"intentional draw failure"];
    [super _darlingRenderPreparedLayerTreeAtTime:time];
}
- (void)endFrame {
    self.ends++;
    [self.events addObject:@"end"];
    [super endFrame];
}
- (void)dealloc {
    [_events release];
    [super dealloc];
}
@end

@interface Source : NSObject <CALayerDelegate>
@property BOOL disableActions;
@property unsigned calls;
@property(retain) CALayer *child;
@property(retain) NSMutableArray *events;
@end
@implementation Source
- (void)displayLayer:(CALayer *)layer {
    self.calls++;
    [self.events addObject:@"display"];
    layer.contents = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:self.disableActions];
    CALayer *child = [CALayer layer];
    [layer addSublayer:child];
    child.bounds = CGRectMake(0, 0, 16, 16);
    child.position = CGPointMake(8, 8);
    CGColorRef color = CGColorCreateGenericRGB(1, 0, 0, 1);
    child.backgroundColor = color;
    CGColorRelease(color);
    self.child = child;
    [CATransaction commit];
}
- (void)dealloc {
    [_child release];
    [_events release];
    [super dealloc];
}
@end

static void CheckRedPixel(void) {
    uint8_t pixel[4];
    glReadPixels(8, 8, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    GLenum error = glGetError();
    fprintf(stderr, "ANIMATION FRAME PIXEL %u,%u,%u,%u error=%u\n",
            pixel[0], pixel[1], pixel[2], pixel[3], error);
    Require(pixel[0] == 255 && pixel[1] == 0 && pixel[2] == 0 && pixel[3] == 255 &&
            error == GL_NO_ERROR,
            "completed animation draws the authored red geometry");
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    for (unsigned disabled = 0; disabled <= 1; disabled++) {
        CALayerContext *context = [[NSClassFromString(@"CALayerContext") alloc]
                initWithFrame:CGRectMake(0, 0, 16, 16)];
        Require(context.glContext != NULL, "GL context is available");
        CGLSetCurrentContext(context.glContext);
        GLuint framebuffer, color;
        glGenFramebuffersEXT(1, &framebuffer);
        glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, framebuffer);
        glGenRenderbuffersEXT(1, &color);
        glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, color);
        glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, 16, 16);
        glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT,
                GL_RENDERBUFFER_EXT, color);
        Require(glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) == GL_FRAMEBUFFER_COMPLETE_EXT,
                "offscreen framebuffer is complete");

        NSMutableArray *events = [NSMutableArray array];
        FrameRenderer *renderer = (FrameRenderer *)[[FrameRenderer rendererWithCGLContext:context.glContext options:nil] retain];
        renderer.events = events;
        renderer.exactTime = YES;
        Ivar rendererIvar = class_getInstanceVariable([context class], "_renderer");
        id previous = object_getIvar(context, rendererIvar);
        object_setIvar(context, rendererIvar, renderer);
        [previous release];

        Source *source = [[Source alloc] init];
        source.disableActions = disabled;
        source.events = events;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        CALayer *root = [CALayer layer];
        root.bounds = CGRectMake(0, 0, 16, 16);
        root.anchorPoint = CGPointZero;
        root.position = CGPointZero;
        root.delegate = source;
        [CATransaction commit];
        [root setNeedsDisplay];
        [context setLayer:root];
        [context render];
        NSArray *firstFrame = @[@"display", @"begin", @"draw", @"end"];
        fprintf(stderr, "ANIMATION FRAME disabled=%u events=%s\n",
                disabled, [[events description] UTF8String]);
        Require([events isEqual:firstFrame], "display-created layers precede exactly one frame");
        Require(renderer.begins == 1 && renderer.ends == 1, "normal render pairs one begin/end");
        if (!disabled) {
            CAAnimation *bounds = [source.child animationForKey:@"bounds"];
            CAAnimation *position = [source.child animationForKey:@"position"];
            Require(bounds != nil && position != nil, "callback created bounds and position animations");
            Require(bounds.beginTime > 0 && bounds.beginTime == renderer.frameTime &&
                    position.beginTime == renderer.frameTime,
                    "callback-created animations start at the draw frame time");
            // Let the real authored quarter-second animation expire without pumping its timer.
            usleep(300000);
        }
        [context timer:nil];
        Require(renderer.begins == 2 && renderer.ends == 2, "timer owns one begin/end through render");
        Require(source.calls == 1, "prepared content is retained between frames");
        Require([source.child animationForKey:@"bounds"] == nil &&
                [source.child animationForKey:@"position"] == nil,
                "completed animations retire before drawing the model geometry");
        CheckRedPixel();

        renderer.exactTime = NO;
        [renderer beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
        [renderer render];
        [renderer endFrame];
        Require(renderer.begins == 3 && renderer.ends == 3,
                "public CARenderer preserves caller-owned begin/render/end");
        CheckRedPixel();
        renderer.exactTime = YES;
        renderer.throwDraw = YES;
        BOOL caught = NO;
        @try {
            [context render];
        } @catch (NSException *exception) {
            caught = [exception.name isEqual:@"FrameDrawTest"];
        }
        Require(caught && renderer.begins == 4 && renderer.ends == 4,
                "failed prepared drawing still closes its frame and propagates the exception");
        renderer.throwDraw = NO;

        root.delegate = nil;
        [context setLayer:nil];
        [context invalidate];
        glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
        glDeleteFramebuffersEXT(1, &framebuffer);
        glDeleteRenderbuffersEXT(1, &color);
        [source release];
        [context release];
    }
    [pool drain];
    fputs("PREPARED ROOT FRAME TIME/LIFECYCLE/PIXELS/EXCEPTION PASS\n", stderr);
    return 0;
}
