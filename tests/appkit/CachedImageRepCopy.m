#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>

static int destroyedSurfaces;

// A target-only ownership probe. It supplies a real bitmap graphics context,
// without constructing or showing an NSWindow. It is not a native-window oracle.
@interface TrackedCacheSurface : NSObject {
    unsigned char _pixels[16 * 16 * 4];
    CGContextRef _bitmap;
    NSGraphicsContext *_context;
}
- (NSGraphicsContext *)graphicsContext;
@end

@implementation TrackedCacheSurface
- (instancetype)init {
    self = [super init];
    if (self != nil) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        _bitmap = CGBitmapContextCreate(_pixels, 16, 16, 8, 16 * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        assert(_bitmap != NULL);
        CGContextSetRGBFillColor(_bitmap, 1, 0, 0, 1);
        CGContextFillRect(_bitmap, CGRectMake(0, 0, 16, 16));
        _context = [[NSGraphicsContext graphicsContextWithCGContext:_bitmap flipped:NO] retain];
    }
    return self;
}

- (NSGraphicsContext *)graphicsContext {
    return _context;
}

- (void)dealloc {
    destroyedSurfaces++;
    [_context release];
    CGContextRelease(_bitmap);
    [super dealloc];
}
@end

int main(void) {
    @autoreleasepool {
        // NSShowAllWindows must stay disabled: this test never orders a window.
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"NSShowAllWindows"];
        TrackedCacheSurface *surface = [[TrackedCacheSurface alloc] init];
        NSCachedImageRep *original = [[NSCachedImageRep alloc]
            initWithWindow:(NSWindow *)surface rect:NSMakeRect(0, 0, 16, 16)];
        [surface release];
        NSCachedImageRep *copy = [original copy];
        [original release];
        assert(destroyedSurfaces == 0);

        unsigned char output[16 * 16 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef bitmap = CGBitmapContextCreate(output, 16, 16, 8, 16 * 4,
            space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        assert(bitmap != NULL);
        NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithCGContext:bitmap flipped:NO];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:context];
        assert([copy drawInRect:NSMakeRect(0, 0, 16, 16)]);
        [NSGraphicsContext restoreGraphicsState];

        for (int index = 0; index < 16 * 16; index++) {
            assert(output[index * 4] == 255 && output[index * 4 + 1] == 0);
            assert(output[index * 4 + 2] == 0 && output[index * 4 + 3] == 255);
        }
        [copy release];
        assert(destroyedSurfaces == 1);
        CGContextRelease(bitmap);
        CGColorSpaceRelease(space);
        puts("PASS copied cached representation owns its surface and renders after original release");
    }
    return 0;
}
