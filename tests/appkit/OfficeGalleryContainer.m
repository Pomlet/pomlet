#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include "X11WindowPixels.h"

@interface NSObject (GalleryContainerFixture)
- (id)initWithLayoutSize:(NSUInteger)size;
- (void)setDataSource:(id)source;
- (void)updateEntireGallery;
- (void)scrollToTargetPage:(NSUInteger)page;
- (NSUInteger)numberOfPages;
@end

// The installed OUIGalleryDataSource protocol supplies selectors and encodings.
// Owned content lets Office build its real gallery without Word document state.
@interface ContainerSource : NSObject
@property(assign) id galleryView;
@property CGFloat imageScaleFactor;
@property(retain) NSImage *image;
@property(retain) NSImage *alternateImage;
@end
@implementation ContainerSource
- (NSString *)identifier { return @"PomletGalleryFixture"; }
- (NSString *)title { return @"Fixture"; }
- (NSUInteger)categoryCount { return 1; }
- (NSString *)categoryTitle:(NSUInteger)category { return @"Fixture"; }
- (NSUInteger)numberOfItems { return 16; }
- (NSUInteger)numberOfItemsInCategory:(NSUInteger)category { return 16; }
- (NSString *)titleForItem:(NSUInteger)item inCategory:(NSUInteger)category { return @""; }
- (NSString *)toolTipForItem:(NSUInteger)item inCategory:(NSUInteger)category { return @""; }
- (NSString *)descriptionForItem:(NSUInteger)item inCategory:(NSUInteger)category { return @""; }
- (NSString *)autoIDForItem:(NSUInteger)item inCategory:(NSUInteger)category { return [NSString stringWithFormat:@"Fixture%lu", (unsigned long)item]; }
- (BOOL)isItemSelected:(NSUInteger)item inCategory:(NSUInteger)category { return NO; }
- (NSSize)sizeOfItemImage:(NSUInteger)item inCategory:(NSUInteger)category { return NSMakeSize(70, 47); }
- (NSImage *)imageForItem:(NSUInteger)item inCategory:(NSUInteger)category { return (item / 4) % 2 ? self.alternateImage : self.image; }
- (BOOL)shouldRenderForDarkBackgroundForGallery:(id)gallery { return NO; }
- (int)layoutType { return 0; }
- (int)anchorType { return 0; }
- (NSMenu *)contextualMenuForItem:(NSUInteger)item inCategory:(NSUInteger)category { return nil; }
- (BOOL)shouldAppearAsMenuItemForItem:(NSUInteger)item category:(NSUInteger)category { return NO; }
- (NSInteger)indentationLevelForItem:(NSUInteger)item category:(NSUInteger)category { return 0; }
- (BOOL)isItemEnabled:(NSUInteger)item inCategory:(NSUInteger)category { return YES; }
- (BOOL)isItemVisible:(NSUInteger)item inCategory:(NSUInteger)category { return YES; }
- (NSSize)hintedSizeOfItemImages { return NSMakeSize(70, 47); }
- (BOOL)shouldAutomaticallyScrollToSelectionOnAppear { return NO; }
- (BOOL)shouldAutomaticallyScrollToUserSelection { return NO; }
- (BOOL)isEnabled { return YES; }
- (BOOL)shouldHideItemTitleAtIndex:(NSUInteger)item inCategory:(NSUInteger)category { return YES; }
- (int)textPositionForItem:(NSUInteger)item inCategory:(NSUInteger)category { return 0; }
- (NSUInteger)numberOfItemsPerColumnInRibbon { return 1; }
- (NSUInteger)numberOfItemsPerRowInRibbonWithLayoutSize:(NSInteger)size { return 4; }
- (NSUInteger)minimumItemsPerRowInRibbonWithLayoutSize:(NSInteger)size { return 4; }
- (void)dealloc {
    [_image release];
    [_alternateImage release];
    [super dealloc];
}
@end

static NSScrollView *findScroll(NSView *view) {
    if ([view isKindOfClass:[NSScrollView class]])
        return (NSScrollView *)view;
    for (NSView *child in view.subviews) {
        NSScrollView *result = findScroll(child);
        if (result != nil)
            return result;
    }
    return nil;
}

static unsigned windowRed(NSWindow *window, unsigned *blue) {
    CGImageRef image = CGBitmapContextCreateImage(window.graphicsContext.CGContext);
    assert(image != NULL);
    unsigned char pixels[800 * 200 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 800, 200, 8, 3200, rgb,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    CGContextDrawImage(context, CGRectMake(0, 0, 800, 200), image);
    CGImageRelease(image);
    unsigned red = 0, blueCount = 0;
    for (NSUInteger i = 0; i < 800 * 200; i++) {
        unsigned char *p = pixels + i * 4;
        red += p[0] > 150 && p[1] < 80 && p[2] < 80 && p[3] > 100;
        blueCount += p[0] < 80 && p[1] < 80 && p[2] > 150 && p[3] > 100;
    }
    CGContextRelease(context);
    uint32_t screen[800 * 200];
    X11WindowReadRGB(window, 800, 200, screen);
    unsigned screenRed = 0, screenBlue = 0;
    for (NSUInteger i = 0; i < 800 * 200; i++) {
        unsigned r = (screen[i] >> 16) & 255, g = (screen[i] >> 8) & 255, b = screen[i] & 255;
        screenRed += r > 150 && g < 80 && b < 80;
        screenBlue += r < 80 && g < 80 && b > 150;
    }
    fprintf(stderr, "OFFICE GALLERY X11 red=%u blue=%u\n", screenRed, screenBlue);
    assert(screenRed == red && screenBlue == blueCount);
    if (blue != NULL) *blue = blueCount;
    return red;
}

int main(void) {
    @autoreleasepool {
        NSView *ordinary = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
        ordinary.needsDisplay = NO;
        [ordinary setBoundsOrigin:NSMakePoint(5, 0)];
        assert(!ordinary.needsDisplay);
        [NSApplication sharedApplication];
        assert([[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso99.framework"] load]);
        Class cls = NSClassFromString(@"OUIGalleryInRibbonView");
        assert(cls != Nil);
        ContainerSource *source = [[[ContainerSource alloc] init] autorelease];
        source.imageScaleFactor = 1;
        NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:70 pixelsHigh:47 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
            isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:280 bitsPerPixel:32] autorelease];
        assert(rep != nil);
        for (NSUInteger i = 0; i < 70 * 47; i++) {
            unsigned char *p = rep.bitmapData + i * 4;
            p[0] = p[3] = 255;
            p[1] = p[2] = 0;
        }
        source.image = [[[NSImage alloc] initWithSize:NSMakeSize(70, 47)] autorelease];
        [source.image addRepresentation:rep];
        NSBitmapImageRep *alternate = [rep copy];
        for (NSUInteger i = 0; i < 70 * 47; i++) {
            unsigned char *p = alternate.bitmapData + i * 4;
            p[0] = 0;
            p[2] = 255;
        }
        source.alternateImage = [[[NSImage alloc] initWithSize:NSMakeSize(70, 47)] autorelease];
        [source.alternateImage addRepresentation:alternate];
        [alternate release];
        NSView *gallery = [[[cls alloc] initWithLayoutSize:0] autorelease];
        assert(gallery != nil);
        [gallery setDataSource:source];
        gallery.frame = NSMakeRect(20, 20, 340, 60);
        [gallery updateEntireGallery];
        NSScrollView *scroll = findScroll(gallery);
        assert(scroll != nil && scroll.documentView != nil);
        NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 200)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO] autorelease];
        window.releasedWhenClosed = NO;
        window.contentView.wantsLayer = YES;
        [window.contentView addSubview:gallery];
        [window orderFront:nil];
        [window display];
        unsigned initial = windowRed(window, NULL);
        fprintf(stderr, "OFFICE GALLERY CONTAINER initialClip=%d red=%u\n", scroll.contentView.clipsToBounds, initial);
        assert(initial > 100);
        unsigned counts[2];
        for (NSUInteger clipped = 0; clipped < 2; clipped++) {
            scroll.contentView.clipsToBounds = clipped;
            [window display];
            counts[clipped] = windowRed(window, NULL);
            fprintf(stderr, "OFFICE GALLERY CONTAINER clipped=%lu red=%u viewport=%.0fx%.0f document=%.0fx%.0f\n",
                (unsigned long)clipped, counts[clipped], scroll.contentView.bounds.size.width,
                scroll.contentView.bounds.size.height, scroll.documentView.frame.size.width,
                scroll.documentView.frame.size.height);
            assert(counts[clipped] > 100);
        }
        assert(counts[1] < counts[0]);
        assert([gallery numberOfPages] >= 2);
        for (NSUInteger page = 0; page < 2; page++) {
            [gallery scrollToTargetPage:page];
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
            [window displayIfNeeded];
            unsigned blue = 0;
            unsigned red = windowRed(window, &blue);
            fprintf(stderr, "OFFICE GALLERY PAGE index=%lu red=%u blue=%u origin=%.0f layerOrigin=%.0f\n",
                (unsigned long)page, red, blue, scroll.contentView.bounds.origin.x, scroll.contentView.layer.bounds.origin.x);
            assert(page ? (blue > 100 && red == 0) : (red > 100 && blue == 0));
        }
        [window orderOut:nil];
        puts("OFFICE GALLERY CONTAINER PASS native layout and clipped image drawing");
    }
    return 0;
}
