#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>

@interface Source : NSObject <CALayerDelegate> {
    NSString *_name;
    NSMutableArray *_events;
    Source *_childSource;
}
- initWithName:(NSString *)name events:(NSMutableArray *)events child:(Source *)child;
@end
@implementation Source
- initWithName:(NSString *)name events:(NSMutableArray *)events child:(Source *)child {
    _name = [name retain];
    _events = [events retain];
    _childSource = [child retain];
    return self;
}
- (void)dealloc {
    [_name release];
    [_events release];
    [_childSource release];
    [super dealloc];
}
- (void)displayLayer:(CALayer *)layer {
    [_events addObject:_name];
    if (_childSource != nil) {
        layer.contents = nil;
        CALayer *child = [CALayer layer];
        child.frame = CGRectMake(0, 0, 16, 32);
        child.delegate = _childSource;
        [child setNeedsDisplay];
        [layer addSublayer:child];
        CALayer *transparent = [CALayer layer];
        transparent.frame = CGRectMake(0, 0, 8, 8);
        [layer addSublayer:transparent];
        CALayer *gray = [CALayer layer];
        gray.frame = CGRectMake(20, 20, 8, 8);
        CGColorRef black = CGColorCreateGenericGray(0, 0.5);
        gray.backgroundColor = black;
        gray.opacity = 0.5;
        CGColorRelease(black);
        [layer addSublayer:gray];
    } else {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef bitmap = CGBitmapContextCreate(NULL, 16, 32, 8, 64, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGContextSetRGBFillColor(bitmap, 1, 0, 0, 1);
        CGContextFillRect(bitmap, CGRectMake(0, 0, 16, 32));
        CGImageRef image = CGBitmapContextCreateImage(bitmap);
        layer.contents = (id)image;
        CGImageRelease(image);
        CGContextRelease(bitmap);
        CGColorSpaceRelease(space);
    }
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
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
    GLuint framebuffer, color;
    glGenFramebuffersEXT(1, &framebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, framebuffer);
    glGenRenderbuffersEXT(1, &color);
    glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, color);
    glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, 32, 32);
    glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_RENDERBUFFER_EXT, color);
    GLenum status = glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT);
    if (status != GL_FRAMEBUFFER_COMPLETE_EXT) {
        fprintf(stderr, "RENDERER FBO UNAVAILABLE status=%x\n", status);
        return 77;
    }
    glViewport(0, 0, 32, 32);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, 32, 0, 32, -1024, 1024);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
    NSMutableArray *events = [NSMutableArray array];
    Source *child = [[Source alloc] initWithName:@"child" events:events child:nil];
    Source *source = [[Source alloc] initWithName:@"root" events:events child:child];
    CALayer *root = [CALayer layer];
    root.bounds = CGRectMake(0, 0, 32, 32);
    root.anchorPoint = CGPointZero;
    root.position = CGPointZero;
    CGColorRef white = CGColorCreateGenericRGB(1, 1, 1, 1);
    root.backgroundColor = white;
    CGColorRelease(white);
    root.delegate = source;
    [root setNeedsDisplay];
    CARenderer *renderer = [CARenderer rendererWithCGLContext:context options:nil];
    renderer.bounds = root.bounds;
    renderer.layer = root;
    [CATransaction flush];
    fprintf(stderr, "RENDERER afterFlush events=%s\n", [[events description] UTF8String]);
    [renderer beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
    fprintf(stderr, "RENDERER afterBegin events=%s\n", [[events description] UTF8String]);
    [renderer addUpdateRect:root.bounds];
    [renderer render];
    fprintf(stderr, "RENDERER afterRender events=%s\n", [[events description] UTF8String]);
    [renderer endFrame];
    glFinish();
    uint8_t red[4];
    uint8_t background[4];
    uint8_t transparent[4];
    glReadPixels(12, 12, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, red);
    glReadPixels(24, 12, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, background);
    glReadPixels(4, 4, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, transparent);
    fprintf(stderr, "RENDERER PIXELS child=%u,%u,%u,%u background=%u,%u,%u,%u transparent=%u,%u,%u,%u\n",
            red[0], red[1], red[2], red[3],
            background[0], background[1], background[2], background[3],
            transparent[0], transparent[1], transparent[2], transparent[3]);
    NSCAssert(([events isEqualToArray:@[@"root", @"child"]]), @"delegate-created child is displayed after root");
    NSCAssert(red[0] == 255 && red[1] == 0 && red[2] == 0 && red[3] == 255, @"child pixels");
    NSCAssert(background[0] == 255 && background[1] == 255 && background[2] == 255 && background[3] == 255, @"background pixels");
    NSCAssert(transparent[0] == 255 && transparent[1] == 0 && transparent[2] == 0 && transparent[3] == 255, @"nil-content child preserves pixels");
    uint8_t gray[4];
    glReadPixels(24, 24, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, gray);
    fprintf(stderr, "NATIVE GRAY PIXEL %u,%u,%u,%u\n", gray[0], gray[1], gray[2], gray[3]);
    NSCAssert(gray[0] >= 190 && gray[0] <= 192 && gray[1] == gray[0] && gray[2] == gray[0] && gray[3] == 255, @"gray alpha and opacity");
    [[root.sublayers objectAtIndex:0] setContents:nil];
    [CATransaction flush];
    [renderer beginFrameAtTime:CACurrentMediaTime() timeStamp:NULL];
    [renderer addUpdateRect:root.bounds];
    [renderer render];
    [renderer endFrame];
    glFinish();
    uint8_t removed[4];
    glReadPixels(12, 12, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, removed);
    NSCAssert(removed[0] == 255 && removed[1] == 255 && removed[2] == 255 && removed[3] == 255, @"removed image is transparent");
    fputs("NATIVE BACKGROUND PASS\n", stderr);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    glDeleteFramebuffersEXT(1, &framebuffer);
    glDeleteRenderbuffersEXT(1, &color);
    [source release];
    [child release];
    CGLSetCurrentContext(NULL);
    CGLReleaseContext(context);
    [pool drain];
    return 0;
}
