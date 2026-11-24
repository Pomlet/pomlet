#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface ViewportDocument : NSView
@end
@implementation ViewportDocument
- (void)drawRect:(NSRect)dirty {
    [[NSColor redColor] setFill];
    NSRectFill(NSMakeRect(0, 0, 24, 24));
    [[NSColor blueColor] setFill];
    NSRectFill(NSMakeRect(24, 0, 24, 24));
}
@end

@interface ClipArchive : NSObject <NSCoding> {
@public
    NSInteger mode;
}
@end
@implementation ClipArchive
- (Class)classForKeyedArchiver { return [NSClipView class]; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeRect:NSMakeRect(8, 4, 24, 24) forKey:@"NSFrame"];
    [coder encodeInt:256 forKey:@"NSvFlags"];
    [coder encodeInt:0 forKey:@"NScvFlags"];
    if (mode >= 0)
        [coder encodeBool:mode != 0 forKey:@"NSViewClipsToBoundsKeyName"];
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

static void checkViewport(NSClipView *clip, BOOL clipped) {
    assert(clip.clipsToBounds == clipped);
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 64, 32)] autorelease];
    ViewportDocument *document = [[[ViewportDocument alloc] initWithFrame:NSMakeRect(0, 0, 48, 24)] autorelease];
    clip.drawsBackground = NO;
    clip.documentView = document;
    [root addSubview:clip];
    for (NSUInteger scrolled = 0; scrolled < 2; scrolled++) {
        [clip scrollToPoint:NSMakePoint(scrolled * 12, 0)];
        NSBitmapImageRep *rep = [root bitmapImageRepForCachingDisplayInRect:root.bounds];
        assert(rep != nil);
        [root cacheDisplayInRect:root.bounds toBitmapImageRep:rep];
        NSUInteger blue = 0;
        for (NSInteger y = 0; y < rep.pixelsHigh; y++) {
            for (NSInteger x = 0; x < rep.pixelsWide; x++) {
                unsigned char *pixel = rep.bitmapData + y * rep.bytesPerRow + x * 4;
                blue += pixel[0] < 20 && pixel[1] < 20 && pixel[2] > 240 && pixel[3] > 240;
            }
        }
        assert(blue == (clipped ? scrolled * 12 * 24 : 24 * 24));
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSClipView *clip = [[[NSClipView alloc] initWithFrame:NSMakeRect(8, 4, 24, 24)] autorelease];
        checkViewport(clip, YES);
        clip = [[[NSClipView alloc] initWithFrame:NSMakeRect(8, 4, 24, 24)] autorelease];
        clip.clipsToBounds = NO;
        checkViewport(clip, NO);
        for (NSInteger mode = -1; mode <= 1; mode++) {
            ClipArchive *proxy = [[[ClipArchive alloc] init] autorelease];
            proxy->mode = mode;
            NSData *data = [NSKeyedArchiver archivedDataWithRootObject:proxy];
            clip = [NSKeyedUnarchiver unarchiveObjectWithData:data];
            checkViewport(clip, mode != 0);
        }
        puts("CLIP VIEW VIEWPORT PASS defaults, scrolling, archive defaults and explicit overrides");
    }
    return 0;
}
