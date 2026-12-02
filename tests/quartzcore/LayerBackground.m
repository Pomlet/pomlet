#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <QuartzCore/CALayerContext.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>

@interface CALayerContext (TextureAssignmentTest)
- (void)assignTextureIdsToLayerTree:(CALayer *)layer;
@end

@interface CALayer (TextureTest)
- (NSNumber *)_textureId;
- (BOOL)_contentsDirty;
- (void)_clearContentsDirty;
@end

@interface Tile : CALayer { NSUInteger _uploads; }
- (NSUInteger)uploads;
@end
@implementation Tile
- (void)_clearContentsDirty {
    _uploads++;
    [super _clearContentsDirty];
}
- (NSUInteger)uploads { return _uploads; }
@end

@interface Source : NSObject <CALayerDelegate> {
    NSUInteger _calls;
    BOOL _createChild;
    Tile *_child;
    NSMutableArray *_events;
}
- initWithEvents:(NSMutableArray *)events createChild:(BOOL)create;
- (NSUInteger)calls;
- (Tile *)child;
@end
@implementation Source
- initWithEvents:(NSMutableArray *)events createChild:(BOOL)create {
    _events = [events retain];
    _createChild = create;

    return self;
}
- (void)dealloc {
    [_child release];
    [_events release];
    [super dealloc];
}
- (NSUInteger)calls { return _calls; }
- (Tile *)child { return _child; }
- (void)displayLayer:(CALayer *)layer {
    _calls++;
    [_events addObject:_createChild ? @"root" : @"child"];
    if (_createChild) {
        layer.contents = nil;
        _child = [Tile new];
        _child.frame = CGRectMake(0, 0, 16, 32);
        _child.delegate = self;
        [layer addSublayer:_child];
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
        [_child setNeedsDisplay];
        _createChild = NO;
    } else {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGBitmapInfo format = getenv("POMLET_PREP_RGBA") == NULL
                ? (CGBitmapInfo)(kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little)
                : (CGBitmapInfo)kCGImageAlphaPremultipliedLast;
        CGContextRef bitmap = CGBitmapContextCreate(NULL, 16, 32, 8, 64, space, format);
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

@interface Unsupplied : NSObject <CALayerDelegate> { NSUInteger _calls; }
- (NSUInteger)calls;
@end
@implementation Unsupplied
- (void)displayLayer:(CALayer *)layer {
    _calls++;
}
- (NSUInteger)calls { return _calls; }
@end

@interface Context : CALayerContext { BOOL _assignedChild; }
- (void)assignTextureIdsToLayerTree:(CALayer *)layer;
- (BOOL)assignedChild;
@end
@implementation Context
- (void)assignTextureIdsToLayerTree:(CALayer *)layer {
    [super assignTextureIdsToLayerTree:layer];
    if ([layer isKindOfClass:[Tile class]])
        _assignedChild = [layer _textureId] != nil && [[layer _textureId] unsignedIntValue] != 0;
}
- (BOOL)assignedChild { return _assignedChild; }
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    (void)[NSApplication sharedApplication];
    Context *context = [[Context alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
    if (context.glContext == NULL) {
        fputs("CONTEXT GL UNAVAILABLE\n", stderr);
        return 77;
    }

    CGLSetCurrentContext(context.glContext);
    if (glGetString(GL_VERSION) == NULL) {
        fputs("CONTEXT CURRENT GL UNAVAILABLE\n", stderr);
        return 77;
    }

    GLuint framebuffer, color;
    glGenFramebuffersEXT(1, &framebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, framebuffer);
    glGenRenderbuffersEXT(1, &color);
    glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, color);
    glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, 32, 32);
    glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_RENDERBUFFER_EXT, color);
    if (glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) != GL_FRAMEBUFFER_COMPLETE_EXT) {
        fputs("CONTEXT FBO UNAVAILABLE\n", stderr);
        return 77;
    }

    NSMutableArray *events = [NSMutableArray array];
    Source *source = [[Source alloc] initWithEvents:events createChild:YES];
    CALayer *root = [CALayer layer];
    root.bounds = CGRectMake(0, 0, 32, 32);
    root.anchorPoint = CGPointZero;
    root.position = CGPointZero;
    CGColorRef white = CGColorCreateGenericRGB(1, 1, 1, 1);
    root.backgroundColor = white;
    CGColorRelease(white);
    root.delegate = source;
    [root setNeedsDisplay];

    [context setLayer:root];
    [context render];
    Tile *child = source.child;
    if (source.calls != 2 || ![events isEqualToArray:@[@"root", @"child"]] ||
        !context.assignedChild || child == nil || [child uploads] != 1 || [child _contentsDirty]) {
        fputs("CONTEXT PREPARATION OR UPLOAD FAILED\n", stderr);
        return 21;
    }

    glFinish();
    uint8_t pixel[4];
    glReadPixels(12, 12, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    fprintf(stderr, "CONTEXT PIXEL %u,%u,%u,%u calls=%lu uploads=%lu\n", pixel[0], pixel[1], pixel[2], pixel[3], (unsigned long)source.calls, (unsigned long)child.uploads);
    if (pixel[0] != 255 || pixel[1] != 0 || pixel[2] != 0 || pixel[3] != 255)
        return 22;

    [context render];
    if (source.calls != 2 || ![events isEqualToArray:@[@"root", @"child"]] || [child uploads] != 1) {
        fputs("CONTEXT REUPLOADED CLEAN IMAGE\n", stderr);
        return 23;
    }

    uint8_t background[4];
    uint8_t transparent[4];
    uint8_t gray[4];
    glReadPixels(24, 12, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, background);
    glReadPixels(4, 4, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, transparent);
    glReadPixels(24, 24, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, gray);
    fprintf(stderr, "BACKGROUND PIXELS white=%u,%u,%u,%u transparent=%u,%u,%u,%u gray=%u,%u,%u,%u\n",
            background[0], background[1], background[2], background[3],
            transparent[0], transparent[1], transparent[2], transparent[3],
            gray[0], gray[1], gray[2], gray[3]);
    if (background[0] != 255 || background[1] != 255 || background[2] != 255 || background[3] != 255)
        return 26;
    if (transparent[0] != 255 || transparent[1] != 0 || transparent[2] != 0 || transparent[3] != 255)
        return 27;
    if (gray[0] < 190 || gray[0] > 192 || gray[1] != gray[0] || gray[2] != gray[0] || gray[3] != 255)
        return 28;

    child.contents = nil;
    [context render];
    uint8_t removed[4];
    glReadPixels(12, 12, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, removed);
    if (removed[0] != 255 || removed[1] != 255 || removed[2] != 255 || removed[3] != 255)
        return 29;
    fputs("BACKGROUND REMOVED CONTENTS PASS\n", stderr);

    root.delegate = nil;
    child.delegate = nil;
    [context setLayer:nil];
    [source release];

    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    glDeleteFramebuffersEXT(1, &framebuffer);
    glDeleteRenderbuffersEXT(1, &color);
    CGLSetCurrentContext(NULL);
    [context release];
    [pool drain];
    fputs("LAYER BACKGROUND PASS\n", stderr);
    return 0;
}
