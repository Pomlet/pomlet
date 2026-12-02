#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>

#ifdef POMLET_DARLING_CONTEXT
@interface CALayerContext : NSObject
- (instancetype)initWithFrame:(CGRect)rect;
- (CGLContextObj)glContext;
- (void)setLayer:(CALayer *)layer;
- (void)render;
- (void)invalidate;
@end
#endif

int main(void) {
    @autoreleasepool {
#ifdef POMLET_DARLING_CONTEXT
        (void)[NSApplication sharedApplication];
        CALayerContext *owner = [[CALayerContext alloc] initWithFrame:CGRectMake(0, 0, 60, 40)];
        CGLContextObj context = owner.glContext;
        assert(context != NULL);
        CGLSetCurrentContext(context);
#else
    CGLPixelFormatAttribute attributes[] = { kCGLPFAAllowOfflineRenderers, kCGLPFAColorSize, 24, kCGLPFAAlphaSize, 8, 0 };
    CGLPixelFormatObj format = NULL;
    GLint count = 0;
    CGLError error = CGLChoosePixelFormat(attributes, &format, &count);
    if (error != kCGLNoError || format == NULL) {
        fprintf(stderr, "RENDERER CGL UNAVAILABLE choose=%d formats=%d\n", error, count);
        return 77;
    }
    CGLContextObj context = NULL;
    error = CGLCreateContext(format, NULL, &context);
    CGLReleasePixelFormat(format);
    if (error != kCGLNoError || context == NULL) {
        fprintf(stderr, "RENDERER CGL UNAVAILABLE create=%d\n", error);
        return 77;
    }
    CGLSetCurrentContext(context);
#endif
    GLuint framebuffer, color;
    glGenFramebuffersEXT(1, &framebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, framebuffer);
    glGenRenderbuffersEXT(1, &color);
    glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, color);
    glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, 60, 40);
    glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_RENDERBUFFER_EXT, color);
    GLenum status = glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT);
    if (status != GL_FRAMEBUFFER_COMPLETE_EXT) {
        fprintf(stderr, "RENDERER FBO UNAVAILABLE status=%x\n", status);
        return 77;
    }
    glViewport(0, 0, 60, 40);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, 60, 0, 40, -1024, 1024);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();

        unsigned char marker[10 * 6 * 4] = {0};
        for (unsigned y = 0; y < 6; ++y) {
            for (unsigned x = 0; x < 10; ++x) {
                unsigned char *p = marker + 4 * (y * 10 + x);
                p[y < 2 ? 2 : 0] = 255;
                p[3] = 255;
            }
        }
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef imageContext = CGBitmapContextCreate(marker, 10, 6, 8, 40, space,
                                                          kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
        CGImageRef image = CGBitmapContextCreateImage(imageContext);
        for (unsigned geometry = 0; geometry < 2; ++geometry) {
            for (unsigned bits = 0; bits < 8; ++bits) {
                @autoreleasepool {
                    CALayer *layers[3];
                    for (unsigned i = 0; i < 3; ++i) {
                        layers[i] = [[CALayer alloc] init];
                        layers[i].geometryFlipped = (bits >> i) & 1;
                        layers[i].anchorPoint = CGPointZero;
                        layers[i].bounds = CGRectMake(0, 0, i == 0 ? 60 : i == 1 ? 30 : 10,
                                                            i == 0 ? 40 : i == 1 ? 20 : 6);
                        layers[i].position = i == 0 ? CGPointZero : i == 1 ? CGPointMake(10, 8)
                                                                                         : CGPointMake(3, 2);
                        if (i)
                            [layers[i - 1] addSublayer:layers[i]];
                    }
                    if (geometry) {
                        layers[0].bounds = CGRectMake(4, -2, 60, 40);
                        layers[1].bounds = CGRectMake(2, 3, 30, 20);
                        layers[2].bounds = CGRectMake(-1, 4, 10, 6);
                        for (unsigned i = 0; i < 3; ++i)
                            layers[i].anchorPoint = CGPointMake(0.25, 0.75);
                        layers[0].position = CGPointMake(15, 30);
                        layers[1].position = CGPointMake(17.5, 23);
                        layers[2].position = CGPointMake(5.5, 6.5);
                    }

                    layers[2].contents = (id)image;
                    CGPoint zero = [layers[2] convertPoint:layers[2].bounds.origin toLayer:layers[0]];
                    CGPoint endPoint = CGPointMake(CGRectGetMaxX(layers[2].bounds),
                                                   CGRectGetMaxY(layers[2].bounds));
                    CGPoint end = [layers[2] convertPoint:endPoint toLayer:layers[0]];
                    unsigned char pixels[60 * 40 * 4] = {0};
#ifdef POMLET_DARLING_CONTEXT
                    [owner setLayer:layers[0]];
                    [owner render];
#else
                    CARenderer *renderer = [CARenderer rendererWithCGLContext:context options:nil];
                    renderer.bounds = CGRectMake(0, 0, 60, 40);
                    renderer.layer = layers[0];
                    [CATransaction flush];
                    glClearColor(0, 0, 0, 0);
                    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
                    [renderer beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
                    [renderer addUpdateRect:layers[0].bounds];
                    [renderer render];
                    [renderer endFrame];
#endif
                    glFinish();
                    glReadPixels(0, 0, 60, 40, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
                    int redMin = 40, redMax = -1, blueMin = 40, blueMax = -1;
                    int redMinX = 60, redMaxX = -1;
                    for (int y = 0; y < 40; ++y) {
                        for (int x = 0; x < 60; ++x) {
                            unsigned char *p = pixels + 4 * (y * 60 + x);
                            if (p[0] > 200 && p[2] < 20) {
                                redMinX = MIN(redMinX, x);
                                redMaxX = MAX(redMaxX, x);
                                redMin = MIN(redMin, y);
                                redMax = MAX(redMax, y);
                            }
                            if (p[2] > 200 && p[0] < 20) {
                                blueMin = MIN(blueMin, y);
                                blueMax = MAX(blueMax, y);
                            }
                        }
                    }
                    fprintf(stderr, "PIXEL geometry=%u bits=%u convert=%g,%g..%g,%g redY=%d..%d blueY=%d..%d\n",
                            geometry, bits, zero.x, zero.y, end.x, end.y, redMin, redMax, blueMin, blueMax);

                    const int redY[2][8] = {
                        {14, 28, 24, 18, 14, 28, 24, 18},
                        {13, 29, 29, 13, 13, 29, 29, 13}
                    };
                    const int blueY[2][8] = {
                        {10, 24, 20, 14, 10, 24, 20, 14},
                        {9, 25, 25, 9, 9, 25, 25, 9}
                    };
                    const int zeroY[2][8] = {
                        {10, 10, 26, 26, 16, 16, 20, 20},
                        {7, 7, 29, 29, 13, 13, 23, 23}
                    };
                    const int endY[2][8] = {
                        {16, 16, 20, 20, 10, 10, 26, 26},
                        {13, 13, 23, 23, 7, 7, 29, 29}
                    };
                    assert(redMinX == (geometry ? 7 : 13));
                    assert(redMaxX == (geometry ? 16 : 22));
                    assert(redMin == redY[geometry][bits] && redMax == redY[geometry][bits] + 1);
                    assert(blueMin == blueY[geometry][bits] && blueMax == blueY[geometry][bits] + 3);
                    assert(zero.x == (geometry ? 11 : 13) && zero.y == zeroY[geometry][bits]);
                    assert(end.x == (geometry ? 21 : 23) && end.y == endY[geometry][bits]);
                    CGRect rect = [layers[2] convertRect:layers[2].bounds toLayer:layers[0]];
                    assert(rect.origin.x == (geometry ? 11 : 13));
                    assert(rect.origin.y == MIN(zeroY[geometry][bits], endY[geometry][bits]));
                    assert(rect.size.width == 10 && rect.size.height == 6);
#ifdef POMLET_DARLING_CONTEXT
                    [owner setLayer:nil];
#else
                    renderer.layer = nil;
#endif
                    for (unsigned i = 0; i < 3; ++i)
                        [layers[i] release];
                }
            }
        }
        CGImageRelease(image);
        CGContextRelease(imageContext);
        CGColorSpaceRelease(space);
        glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
        glDeleteFramebuffersEXT(1, &framebuffer);
        glDeleteRenderbuffersEXT(1, &color);
        CGLSetCurrentContext(NULL);
#ifdef POMLET_DARLING_CONTEXT
        [owner invalidate];
        [owner release];
#else
        CGLReleaseContext(context);
#endif
        fprintf(stderr, "LAYER FLIP PIXELS PASS\n");
    }
    return 0;
}
