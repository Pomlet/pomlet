#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <pthread.h>

typedef struct {
    unsigned char pixels[64 * 64 * 4];
    CGContextRef port;
    NSGraphicsContext *context;
} Surface;

static void begin(Surface *surface) {
    memset(surface, 0, sizeof(*surface));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    surface->port = CGBitmapContextCreate(surface->pixels, 64, 64, 8, 64 * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    assert(surface->port != NULL);
    surface->context = [[NSGraphicsContext graphicsContextWithCGContext:surface->port flipped:NO] retain];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:surface->context];
}

static void end(Surface *surface) {
    assert([NSGraphicsContext currentContext] == surface->context);
    [NSGraphicsContext restoreGraphicsState];
    [surface->context release];
    CGContextRelease(surface->port);
}

static void draw(NSImage *image, NSRect source) {
    [image drawInRect:NSMakeRect(2, 2, 16, 16) fromRect:source
            operation:NSCompositingOperationCopy fraction:1 respectFlipped:NO hints:nil];
}

static void checkModes(NSImageCacheMode mode, BOOL flipped) {
    __block unsigned calls = 0;
    __block BOOL green = NO;
    NSImage *image = [[NSImage imageWithSize:NSMakeSize(8, 8) flipped:flipped drawingHandler:^BOOL(NSRect rect) {
        calls++;
        assert([NSGraphicsContext currentContext].isFlipped == flipped);
        CGContextRef port = [NSGraphicsContext currentContext].CGContext;
        CGContextSetRGBFillColor(port, !green, green, 0, 1);
        CGContextFillRect(port, rect);
        return YES;
    }] retain];
    image.cacheMode = mode;
    NSUInteger windows = [NSApp windows].count;
    Surface surface;
    begin(&surface);
    for (unsigned i = 0; i < 32; i++)
        draw(image, NSZeroRect);
    unsigned expected = mode == NSImageCacheNever ? 32 : 1;
    fprintf(stderr, "mode=%lu flipped=%d draws=32 callbacks=%u representations=%lu\n",
            (unsigned long)mode, flipped, calls, (unsigned long)image.representations.count);
    assert(calls == expected);
    assert(image.representations.count == 1);
    assert([NSApp windows].count == windows);
    unsigned char *pixel = surface.pixels + (54 * 64 + 8) * 4;
    assert(pixel[0] > 240 && pixel[1] < 15 && pixel[3] > 240);

    green = YES;
    [image recache];
    draw(image, NSZeroRect);
    assert(calls == expected + 1);
    assert(image.representations.count == 1);
    assert(pixel[0] < 15 && pixel[1] > 240 && pixel[3] > 240);
    end(&surface);
    [image release];
}

static void checkResolution(BOOL flipped) {
    __block unsigned calls = 0;
    __block CGFloat largestScale = 0;
    NSImage *image = [[NSImage imageWithSize:NSMakeSize(8, 8) flipped:flipped drawingHandler:^BOOL(NSRect rect) {
        calls++;
        CGContextRef port = [NSGraphicsContext currentContext].CGContext;
        CGAffineTransform transform = CGContextGetCTM(port);
        largestScale = fmax(largestScale, hypot(transform.a, transform.b));
        CGContextSetRGBFillColor(port, 1, 0, 0, 1);
        CGContextFillRect(port, rect);
        return YES;
    }] retain];
    Surface surface;
    begin(&surface);
    draw(image, NSZeroRect);
    assert(calls == 1 && largestScale >= 2);
    CGContextScaleCTM(surface.port, 2, 2);
    draw(image, NSZeroRect);
    assert(largestScale >= 4);
    unsigned before = calls;
    for (unsigned i = 0; i < 16; i++)
        draw(image, NSZeroRect);
    assert(calls == before);

    // A crop has its own pixel density and must also reuse completed draws.
    NSRect source = NSMakeRect(2, 2, 4, 4);
    draw(image, source);
    before = calls;
    for (unsigned i = 0; i < 16; i++)
        draw(image, source);
    assert(calls == before);
    assert(image.representations.count == 1);
    end(&surface);
    [image release];
}

static unsigned concurrentCalls;

static void *drawOnThread(void *argument) {
    @autoreleasepool {
        Surface surface;
        begin(&surface);
        for (unsigned i = 0; i < 64; i++)
            draw((NSImage *)argument, NSZeroRect);
        unsigned char *pixel = surface.pixels + (54 * 64 + 8) * 4;
        assert(pixel[0] > 240 && pixel[1] < 15 && pixel[3] > 240);
        end(&surface);
    }
    return NULL;
}

static void checkConcurrentHits(void) {
    NSImage *image = [[NSImage imageWithSize:NSMakeSize(8, 8) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        __atomic_fetch_add(&concurrentCalls, 1, __ATOMIC_RELAXED);
        CGContextRef port = [NSGraphicsContext currentContext].CGContext;
        CGContextSetRGBFillColor(port, 1, 0, 0, 1);
        CGContextFillRect(port, rect);
        return YES;
    }] retain];
    Surface surface;
    begin(&surface);
    draw(image, NSZeroRect);
    end(&surface);
    pthread_t threads[4];
    for (unsigned i = 0; i < 4; i++)
        assert(pthread_create(&threads[i], NULL, drawOnThread, image) == 0);
    for (unsigned i = 0; i < 4; i++)
        assert(pthread_join(threads[i], NULL) == 0);
    assert(__atomic_load_n(&concurrentCalls, __ATOMIC_RELAXED) == 1);
    [image release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (unsigned mode = NSImageCacheDefault; mode <= NSImageCacheNever; mode++)
            for (unsigned flipped = 0; flipped < 2; flipped++)
                checkModes(mode, flipped);
        checkResolution(NO);
        checkResolution(YES);
        checkConcurrentHits();
        puts("PASS image cache modes, bounded representations, recache, device scale and source crops");
    }
}
