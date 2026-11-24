// Exercises the public bundle lookup that populates Word's native ribbon.
#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

int main(int argc, const char **argv)
{
    assert(argc == 2); // The current Word mso40ui.framework bundle.
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSBundle *bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
    assert(bundle != nil);

    for (NSString *name in @[@"TcidAssets/DefaultCharBorder.normal.M2.16x16",
                            @"TcidAssets/ic_fluent_table.normal.M2.16x16"]) {
        NSImage *image = [bundle imageForResource:name];
        assert(image != nil);
        assert(NSEqualSizes(image.size, NSMakeSize(16, 16)));
        assert(image.representations.count == 2);
        BOOL one = NO, two = NO;
        for (NSBitmapImageRep *representation in image.representations) {
            assert([representation isKindOfClass:[NSBitmapImageRep class]]);
            assert(representation.pixelsWide == representation.pixelsHigh);
            one |= representation.pixelsWide == 16;
            two |= representation.pixelsWide == 32;
            assert(representation.bitsPerPixel == 32 && representation.hasAlpha);
            const unsigned char *pixels = representation.bitmapData;
            assert(pixels != NULL && representation.bytesPerRow >= representation.pixelsWide * 4);
            const NSUInteger alpha = representation.bitmapFormat & NSBitmapFormatAlphaFirst ? 0 : 3;
            BOOL visible = NO;
            for (NSInteger y = 0; y < representation.pixelsHigh; ++y) {
                for (NSInteger x = 0; x < representation.pixelsWide; ++x)
                    visible |= pixels[y * representation.bytesPerRow + x * 4 + alpha] > 0;
            }
            assert(visible);
        }
        assert(one && two);
    }

    [pool drain];
    puts("RIBBON CATALOG IMAGES PASS native light icons at 1x and 2x");
    return 0;
}
