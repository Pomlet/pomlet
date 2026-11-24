#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <QuartzCore/CALayerContext.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>
#include <stdio.h>

@interface CALayer (ContextTest)
- (CALayerContext *)_context;
- (NSNumber *)_textureId;
@end

static NSUInteger contextsDestroyed;
static NSUInteger layersDestroyed;

@interface TrackedContext : CALayerContext
@end
@implementation TrackedContext
- (void)dealloc {
    contextsDestroyed++;
    [super dealloc];
}
@end

@interface TrackedLayer : CALayer
@end
@implementation TrackedLayer
- (void)dealloc {
    layersDestroyed++;
    [super dealloc];
}
@end

static CGImageRef solidImage(CGFloat red, CGFloat green) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(NULL, 16, 16, 8, 64, space,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGContextSetRGBFillColor(bitmap, red, green, 0, 1);
    CGContextFillRect(bitmap, CGRectMake(0, 0, 16, 16));
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    return image;
}

typedef struct { GLuint framebuffer; GLuint color; } Target;

static Target beginTarget(CALayerContext *context, GLsizei width, GLsizei height) {
    CGLSetCurrentContext(context.glContext);
    Target target;
    glGenFramebuffersEXT(1, &target.framebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, target.framebuffer);
    glGenRenderbuffersEXT(1, &target.color);
    glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, target.color);
    glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, width, height);
    glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT,
                               GL_RENDERBUFFER_EXT, target.color);
    NSCAssert(glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) == GL_FRAMEBUFFER_COMPLETE_EXT,
              @"offscreen framebuffer");
    return target;
}

static void endTarget(CALayerContext *context, Target target) {
    CGLSetCurrentContext(context.glContext);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    glDeleteFramebuffersEXT(1, &target.framebuffer);
    glDeleteRenderbuffersEXT(1, &target.color);
}

static BOOL checkPixel(GLint x, GLint y, uint8_t red, uint8_t green) {
    uint8_t pixel[4];
    glReadPixels(x, y, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    fprintf(stderr, "MERGE PIXEL %u,%u,%u,%u\n", pixel[0], pixel[1], pixel[2], pixel[3]);
    return pixel[0] == red && pixel[1] == green && pixel[2] == 0 && pixel[3] == 255;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    NSAutoreleasePool *timerPool = [NSAutoreleasePool new];
    TrackedContext *timerContext = [[TrackedContext alloc] initWithFrame:CGRectMake(0, 0, 1, 1)];
    [timerContext startTimerIfNeeded];
    [timerContext invalidate];
    [timerContext invalidate];
    [timerContext release];
    [timerPool drain];
    if (contextsDestroyed != 1) {
        fputs("CONTEXT TIMER LIFETIME FAIL\n", stderr);
        return 21;
    }

    TrackedLayer *red = [TrackedLayer new];
    TrackedLayer *green = [TrackedLayer new];
    red.frame = CGRectMake(0, 0, 16, 16);
    green.frame = CGRectMake(0, 0, 16, 16);
    red.anchorPoint = CGPointZero;
    green.anchorPoint = CGPointZero;
    red.position = CGPointZero;
    green.position = CGPointZero;
    CGImageRef redImage = solidImage(1, 0);
    CGImageRef greenImage = solidImage(0, 1);
    red.contents = (id)redImage;
    green.contents = (id)greenImage;
    CGImageRelease(redImage);
    CGImageRelease(greenImage);

    TrackedContext *redContext = [[TrackedContext alloc] initWithFrame:CGRectMake(0, 0, 16, 16)];
    TrackedContext *greenContext = [[TrackedContext alloc] initWithFrame:CGRectMake(0, 0, 16, 16)];
    [redContext setLayer:red];
    [greenContext setLayer:green];
    Target redTarget = beginTarget(redContext, 16, 16);
    [redContext render];
    if (!checkPixel(8, 8, 255, 0))
        return 22;
    Target greenTarget = beginTarget(greenContext, 16, 16);
    [greenContext render];
    if (!checkPixel(8, 8, 0, 255))
        return 23;
    if ([red _textureId] == nil || [green _textureId] == nil)
        return 24;

    TrackedLayer *merged = [TrackedLayer new];
    merged.frame = CGRectMake(0, 0, 32, 16);
    merged.anchorPoint = CGPointZero;
    merged.position = CGPointZero;
    green.position = CGPointMake(16, 0);
    [merged addSublayer:red];
    [merged addSublayer:green];
    TrackedContext *mergedContext = [[TrackedContext alloc] initWithFrame:CGRectMake(0, 0, 32, 16)];
    [mergedContext setLayer:merged];
    if ([red _textureId] != nil || [green _textureId] != nil ||
        [red _context] != mergedContext || [green _context] != mergedContext)
        return 25;

    [redContext setLayer:nil];
    [greenContext setLayer:nil];
    if ([red _context] != mergedContext || [green _context] != mergedContext)
        return 26;
    endTarget(redContext, redTarget);
    endTarget(greenContext, greenTarget);
    Target mergedTarget = beginTarget(mergedContext, 32, 16);
    [mergedContext render];
    if (!checkPixel(8, 8, 255, 0) || !checkPixel(24, 8, 0, 255))
        return 27;
    if ([[red _textureId] isEqual:[green _textureId]])
        return 28;

    NSNumber *identifier = [[red _textureId] retain];
    [mergedContext setLayer:merged];
    if ([red _textureId] != identifier)
        return 29;
    [identifier release];
    [redContext invalidate];
    [greenContext invalidate];
    [redContext release];
    [greenContext release];
    if (contextsDestroyed != 3 || CGLGetCurrentContext() != mergedContext.glContext)
        return 30;

    endTarget(mergedContext, mergedTarget);
    [mergedContext setLayer:nil];
    if ([red _context] != nil || [green _context] != nil)
        return 31;
    [mergedContext invalidate];
    [mergedContext release];
    if (contextsDestroyed != 4 || CGLGetCurrentContext() != NULL)
        return 32;
    [merged release];
    [red release];
    [green release];
    [CATransaction commit];
    [pool drain];
    if (layersDestroyed != 3)
        return 33;
    fputs("CONTEXT LIFECYCLE MERGE PASS\n", stderr);
    return 0;
}
