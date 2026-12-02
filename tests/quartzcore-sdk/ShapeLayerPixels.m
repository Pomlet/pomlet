#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>
#ifdef POMLET_DARLING_RENDERER
#import <AppKit/AppKit.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SIDE 64

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SHAPE PIXELS FAIL %s\n", message);
        exit(21);
    }
}

@interface ContentsFlipShape : CAShapeLayer
@property BOOL forcedContentsFlip;
@end
@implementation ContentsFlipShape
- (BOOL)contentsAreFlipped { return self.forcedContentsFlip; }
@end

static CGColorRef color(CGFloat red, CGFloat green, CGFloat blue) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    const CGFloat components[] = { red, green, blue, 1 };
    CGColorRef result = CGColorCreate(space, components);
    CGColorSpaceRelease(space);
    require(result != NULL, "color allocation");
    return result;
}

static CALayer *rootLayer(void) {
    CALayer *root = [CALayer layer];
    root.bounds = CGRectMake(0, 0, SIDE, SIDE);
    root.anchorPoint = CGPointZero;
    root.position = CGPointZero;
    CGColorRef white = color(1, 1, 1);
    root.backgroundColor = white;
    CGColorRelease(white);
    return root;
}

static void setRectPath(CAShapeLayer *shape, CGRect rect) {
    CGPathRef path = CGPathCreateWithRect(rect, NULL);
    shape.path = path;
    CGPathRelease(path);
}

#ifdef POMLET_DARLING_RENDERER
static CGLContextObj glContext;
static GLuint framebuffer;
static GLuint renderbuffer;

static void initializeRenderer(void) {
    (void)[NSApplication sharedApplication];

    CGLPixelFormatAttribute attributes[] = {
        kCGLPFAAllowOfflineRenderers, kCGLPFAColorSize, 24,
        kCGLPFAAlphaSize, 8, 0
    };
    CGLPixelFormatObj format = NULL;
    GLint count = 0;
    CGLError error = CGLChoosePixelFormat(attributes, &format, &count);
    if (error != kCGLNoError || format == NULL) {
        fprintf(stderr, "SHAPE PIXELS CGL UNAVAILABLE choose=%d formats=%d\n", error, count);
        exit(77);
    }

    error = CGLCreateContext(format, NULL, &glContext);
    CGLReleasePixelFormat(format);
    if (error != kCGLNoError || glContext == NULL) {
        fprintf(stderr, "SHAPE PIXELS CGL UNAVAILABLE create=%d\n", error);
        exit(77);
    }
    require(CGLSetCurrentContext(glContext) == kCGLNoError, "current CGL context");

    glGenFramebuffersEXT(1, &framebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, framebuffer);
    glGenRenderbuffersEXT(1, &renderbuffer);
    glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, renderbuffer);
    glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, SIDE, SIDE);
    glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT,
                                GL_RENDERBUFFER_EXT, renderbuffer);
    require(glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) == GL_FRAMEBUFFER_COMPLETE_EXT,
            "complete framebuffer");
    glViewport(0, 0, SIDE, SIDE);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, SIDE, 0, SIDE, -1024, 1024);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
}

static void finishRenderer(void) {
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    glDeleteFramebuffersEXT(1, &framebuffer);
    glDeleteRenderbuffersEXT(1, &renderbuffer);
    CGLSetCurrentContext(NULL);
    CGLReleaseContext(glContext);
}
#endif

static void render(CALayer *root, unsigned char *pixels) {
    memset(pixels, 0, SIDE * SIDE * 4);
#ifdef POMLET_DARLING_RENDERER
    CARenderer *renderer = [CARenderer rendererWithCGLContext:glContext options:nil];
    renderer.bounds = root.bounds;
    renderer.layer = root;
    [renderer beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
    [renderer render];
    [renderer endFrame];
    glFinish();
    glReadPixels(0, 0, SIDE, SIDE, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    require(glGetError() == GL_NO_ERROR, "renderer GL error");
#else
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE * 4,
        space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    require(context != NULL, "bitmap allocation");
    [CATransaction flush];
    [root renderInContext:context];
    CGContextRelease(context);
    CGColorSpaceRelease(space);

    // CALayer bitmap rendering uses top-first rows; compare CGL bottom-first rows.
    unsigned char row[SIDE * 4];
    for (unsigned y = 0; y < SIDE / 2; y++) {
        unsigned char *bottom = pixels + y * SIDE * 4;
        unsigned char *top = pixels + (SIDE - y - 1) * SIDE * 4;
        memcpy(row, bottom, sizeof(row));
        memcpy(bottom, top, sizeof(row));
        memcpy(top, row, sizeof(row));
    }
#endif
}

static unsigned countColor(const unsigned char *pixels, unsigned red,
                           unsigned green, unsigned blue) {
    unsigned count = 0;
    for (unsigned index = 0; index < SIDE * SIDE; index++) {
        const unsigned char *pixel = pixels + 4 * index;
        require(pixel[3] == 255, "opaque scene alpha");
        count += pixel[0] == red && pixel[1] == green && pixel[2] == blue;
    }
    return count;
}

static void checkColors(const char *label, const unsigned char *pixels,
                        unsigned black, unsigned red, unsigned green, unsigned blue) {
    unsigned actualBlack = countColor(pixels, 0, 0, 0);
    unsigned actualRed = countColor(pixels, 255, 0, 0);
    unsigned actualGreen = countColor(pixels, 0, 255, 0);
    unsigned actualBlue = countColor(pixels, 0, 0, 255);
    printf("SHAPE PIXELS %s black=%u red=%u green=%u blue=%u\n",
           label, actualBlack, actualRed, actualGreen, actualBlue);
    fflush(stdout);
    require(actualBlack == black && actualRed == red &&
            actualGreen == green && actualBlue == blue, label);
}

static CGImageRef solidImage(void) {
    unsigned char pixels[8 * 8 * 4];
    for (unsigned index = 0; index < 8 * 8; index++) {
        pixels[4 * index] = 0;
        pixels[4 * index + 1] = 0;
        pixels[4 * index + 2] = 255;
        pixels[4 * index + 3] = 255;
    }
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CFDataRef data = CFDataCreate(NULL, pixels, sizeof(pixels));
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CGImageRef image = CGImageCreate(8, 8, 8, 32, 32, space,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little,
        provider, NULL, NO, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CFRelease(data);
    CGColorSpaceRelease(space);
    require(image != NULL, "authored image allocation");
    return image;
}

int main(void) {
    @autoreleasepool {
        CAShapeLayer *shape = [CAShapeLayer layer];
        require(shape.path == NULL && shape.strokeColor == NULL && shape.fillColor != NULL,
                "default path/colors");
        require(CGColorGetAlpha(shape.fillColor) == 1 && shape.lineWidth == 1 &&
                shape.miterLimit == 10 && shape.strokeStart == 0 && shape.strokeEnd == 1,
                "default numeric properties");
        require(shape.lineDashPattern == nil && shape.lineDashPhase == 0 &&
                [shape.fillRule isEqualToString:kCAFillRuleNonZero] &&
                [shape.lineCap isEqualToString:kCALineCapButt] &&
                [shape.lineJoin isEqualToString:kCALineJoinMiter], "default line properties");
        require(!shape.needsDisplay, "default display state");

        CGMutablePathRef mutable = CGPathCreateMutable();
        CGPathAddRect(mutable, NULL, CGRectMake(8, 8, 16, 16));
        shape.path = mutable;
        CGPathAddRect(mutable, NULL, CGRectMake(32, 32, 16, 16));
        require(CGRectEqualToRect(CGPathGetBoundingBox(shape.path),
                                 CGRectMake(8, 8, 16, 16)), "copied mutable path");
        CGPathRelease(mutable);
        require(!shape.needsDisplay, "path setter preserves display state");
#ifdef POMLET_DARLING_RENDERER
        initializeRenderer();
#endif
        CALayer *root = rootLayer();
        shape.anchorPoint = CGPointZero;
        shape.position = CGPointZero;
        [root addSublayer:shape];
        unsigned char pixels[SIDE * SIDE * 4];
        render(root, pixels);
        checkColors("zero-bounds", pixels, 256, 0, 0, 0);

        shape.bounds = CGRectMake(0, 0, 16, 16);
        render(root, pixels);
        checkColors("out-of-bounds", pixels, 256, 0, 0, 0);
        shape.masksToBounds = YES;
        render(root, pixels);
        checkColors("masked", pixels, 64, 0, 0, 0);
        shape.bounds = CGRectMake(0.5, 0.5, 16, 16);
        render(root, pixels);
        const unsigned char *outside = pixels + 4 * (12 * SIDE + 17);
        const unsigned char *inside = pixels + 4 * (12 * SIDE + 14);
        require(outside[0] == 255 && outside[1] == 255 && outside[2] == 255 &&
                outside[3] == 255, "fractional mask excludes outside sample");
        require(inside[0] == 0 && inside[1] == 0 && inside[2] == 0 &&
                inside[3] == 255, "fractional mask retains inside sample");
        shape.masksToBounds = NO;
        shape.bounds = CGRectMake(0, 0, SIDE, SIDE);

        CGColorRef red = color(1, 0, 0);
        CGColorRef blue = color(0, 0, 1);
        shape.fillColor = red;
        shape.strokeColor = blue;
        shape.lineWidth = 4;
        CGColorRelease(red);
        CGColorRelease(blue);
        render(root, pixels);
        checkColors("owned-fill-stroke", pixels, 0, 144, 0, 256);
        unsigned char first[SIDE * SIDE * 4];
        memcpy(first, pixels, sizeof(first));
        render(root, pixels);
        require(memcmp(first, pixels, sizeof(first)) == 0, "unchanged rerender");
        shape.contentsScale = 2;
        render(root, pixels);
        require(memcmp(first, pixels, sizeof(first)) == 0, "scale-two integer geometry");
        shape.contentsScale = 1;
        render(root, pixels);
        require(memcmp(first, pixels, sizeof(first)) == 0, "scale-one cache recovery");

        shape.strokeColor = NULL;
        blue = color(0, 0, 1);
        shape.fillColor = blue;
        CGColorRelease(blue);
        CGImageRef authored = solidImage();
        shape.contents = (id)authored;
        CGImageRelease(authored);
        id preserved = shape.contents;
        CALayer *child = [CALayer layer];
        child.frame = CGRectMake(8, 8, 8, 8);
        CGColorRef green = color(0, 1, 0);
        child.backgroundColor = green;
        CGColorRelease(green);
        [shape addSublayer:child];
        render(root, pixels);
        checkColors("contents-shape-child", pixels, 0, 3840, 64, 192);
        require(shape.contents == preserved, "authored contents retained");
        [child removeFromSuperlayer];
        shape.contents = nil;
        shape.path = NULL;
        render(root, pixels);
        checkColors("nil-path", pixels, 0, 0, 0, 0);
        setRectPath(shape, CGRectMake(30, 20, 8, 6));
        render(root, pixels);
        checkColors("changed-path", pixels, 0, 0, 0, 48);
        shape.bounds = CGRectMake(4, -3, SIDE, SIDE);
        shape.anchorPoint = CGPointMake(0.25, 0.75);
        shape.position = CGPointMake(20, 40);
        render(root, pixels);
        checkColors("nonzero-bounds-anchor", pixels, 0, 0, 0, 48);
        for (unsigned y = 0; y < SIDE; y++) {
            for (unsigned x = 0; x < SIDE; x++) {
                const unsigned char *pixel = pixels + 4 * (y * SIDE + x);
                BOOL bluePixel = pixel[0] == 0 && pixel[1] == 0 && pixel[2] == 255;
                require(bluePixel == (x >= 30 && x < 38 && y >= 15 && y < 21),
                        "bounds-origin and anchor placement");
            }
        }
#ifdef POMLET_DARLING_RENDERER
        memcpy(first, pixels, sizeof(first));
        blue = color(0, 0, 1);
        shape.strokeColor = blue;
        CGColorRelease(blue);
        shape.strokeStart = 0.25;
        shape.strokeEnd = 0.75;
        BOOL rejected = NO;
        @try {
            render(root, pixels);
        } @catch (NSException *exception) {
            rejected = [exception.name isEqualToString:NSInvalidArgumentException];
        }
        require(rejected, "unsupported partial stroke rejected");
        glReadPixels(0, 0, SIDE, SIDE, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
        require(memcmp(first, pixels, sizeof(first)) == 0,
                "partial-stroke rejection preserves framebuffer");
        puts("SHAPE PIXELS unsupported partial stroke preserves framebuffer");
#endif
        [shape removeFromSuperlayer];

        for (unsigned geometry = 0; geometry < 2; geometry++) {
            for (unsigned contents = 0; contents < 2; contents++) {
                ContentsFlipShape *flipped = [ContentsFlipShape layer];
                flipped.bounds = CGRectMake(0, 0, SIDE, SIDE);
                flipped.anchorPoint = CGPointZero;
                flipped.position = CGPointZero;
                flipped.geometryFlipped = geometry;
                flipped.forcedContentsFlip = contents;
                setRectPath(flipped, CGRectMake(8, 12, 12, 4));
                [root addSublayer:flipped];
                render(root, pixels);
                checkColors("vector-flip", pixels, 48, 0, 0, 0);
                unsigned minimumY = SIDE, maximumY = 0;
                for (unsigned y = 0; y < SIDE; y++) {
                    for (unsigned x = 0; x < SIDE; x++) {
                        const unsigned char *pixel = pixels + 4 * (y * SIDE + x);
                        if (pixel[0] == 0 && pixel[1] == 0 && pixel[2] == 0) {
                            minimumY = MIN(minimumY, y);
                            maximumY = MAX(maximumY, y);
                        }
                    }
                }
                printf("SHAPE PIXELS flip geometry=%u contents=%u y=%u..%u\n",
                       geometry, contents, minimumY, maximumY);
                fflush(stdout);
                require(minimumY == (geometry ? 48 : 12) &&
                        maximumY == (geometry ? 51 : 15), "vector geometry orientation");
                [flipped removeFromSuperlayer];
            }
        }
#ifdef POMLET_DARLING_RENDERER
        finishRenderer();
#endif
        puts("SHAPE PIXELS PASS ownership order masks updates flips");
    }
    return 0;
}
