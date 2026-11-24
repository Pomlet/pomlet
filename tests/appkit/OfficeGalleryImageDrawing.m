#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface NSObject (OfficeGalleryFixture)
- (void)setDataSource:(id)source;
- (void)setImageSize:(NSSize)size;
- (void)reloadImage;
@end

@interface GallerySource : NSObject {
@public
    NSImage *image;
}
@end
@implementation GallerySource
- (CGFloat)imageScaleFactor {
    return 1;
}
- (NSImage *)imageForItem:(NSUInteger)item inCategory:(NSUInteger)category {
    return image;
}
- (BOOL)isItemSelected:(NSUInteger)item inCategory:(NSUInteger)category {
    return NO;
}
@end

static unsigned redPixels(NSView *view)
{
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    assert(rep != nil);
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    unsigned red = 0;
    for (NSInteger y = 0; y < rep.pixelsHigh; ++y) {
        for (NSInteger x = 0; x < rep.pixelsWide; ++x) {
            unsigned char *p = rep.bitmapData + y * rep.bytesPerRow + x * 4;
            red += p[0] > 150 && p[1] < 80 && p[2] < 80 && p[3] > 100;
        }
    }
    return red;
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *path = @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso99.framework";
        assert([[NSBundle bundleWithPath:path] load]);
        Class cls = NSClassFromString(@"OUIGalleryItemButton");
        assert(cls != Nil);
        NSButton *button = [[[cls alloc] initWithFrame:NSMakeRect(0, 0, 80, 54)] autorelease];
        button.title = @"";
        button.bordered = NO;
        GallerySource *source = [[[GallerySource alloc] init] autorelease];
        NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL pixelsWide:70 pixelsHigh:47 bitsPerSample:8
            samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:280 bitsPerPixel:32] autorelease];
        for (NSInteger y = 0; y < rep.pixelsHigh; ++y) {
            for (NSInteger x = 0; x < rep.pixelsWide; ++x) {
                unsigned char *p = rep.bitmapData + y * rep.bytesPerRow + x * 4;
                p[0] = p[3] = 255;
                p[1] = p[2] = 0;
            }
        }
        source->image = [[[NSImage alloc] initWithSize:NSMakeSize(70, 47)] autorelease];
        [source->image addRepresentation:rep];
        [button.cell setDataSource:(id)source];
        [button.cell setImageSize:NSMakeSize(70, 47)];
        [button reloadImage];
        unsigned direct = redPixels(button);
        printf("OFFICE GALLERY DRAWING direct=%u\n", direct);
        assert(direct > 100);

        NSView *document = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 160, 60)] autorelease];
        [document addSubview:button];
        NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 80, 60)] autorelease];
        scroll.documentView = document;
        unsigned scrolled = redPixels(scroll);
        printf("OFFICE GALLERY DRAWING scrolled=%u\n", scrolled);
        assert(scrolled > 100);
        NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO] autorelease];
        window.releasedWhenClosed = NO;
        window.contentView.wantsLayer = YES;
        scroll.frame = NSMakeRect(20, 20, 80, 60);
        [window.contentView addSubview:scroll];
        [window orderFront:nil];
        for (NSUInteger clipped = 0; clipped < 2; clipped++) {
            scroll.contentView.clipsToBounds = clipped;
            NSImage *original = source->image;
            source->image = nil;
            [button reloadImage];
            [window display];
            source->image = original;
            [button reloadImage];
            [window displayIfNeeded];
            CGImageRef image = CGBitmapContextCreateImage(window.graphicsContext.CGContext);
            assert(image != NULL);
            unsigned char pixels[200 * 100 * 4] = {0};
            CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
            CGContextRef context = CGBitmapContextCreate(pixels, 200, 100, 8, 800, rgb,
                kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
            CGColorSpaceRelease(rgb);
            CGContextDrawImage(context, CGRectMake(0, 0, 200, 100), image);
            CGImageRelease(image);
            unsigned red = 0;
            for (NSUInteger i = 0; i < 200 * 100; i++) {
                unsigned char *pixel = pixels + i * 4;
                red += pixel[0] > 150 && pixel[1] < 80 && pixel[2] < 80 && pixel[3] > 100;
            }
            CGContextRelease(context);
            fprintf(stderr, "OFFICE GALLERY WINDOW clipped=%lu red=%u\n", (unsigned long)clipped, red);
            assert(red > 100);
        }
        [window orderOut:nil];
        puts("OFFICE GALLERY IMAGE DRAWING PASS native item cell, scroll hierarchy and window");
    }
    return 0;
}
