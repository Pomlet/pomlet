#import "PomletAssetCatalog.h"
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonDigest.h>

#include <assert.h>
#include <stdio.h>
#include <string.h>

static void digest(const void* bytes, size_t length, char output[65])
{
    assert(length && length <= 65536);
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes, (CC_LONG)length, hash);
    for (unsigned i = 0; i < sizeof(hash); ++i)
        snprintf(output + 2 * i, 3, "%02x", hash[i]);
}

int main(int argc, const char** argv)
{
    assert(argc == 3);
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    NSBundle* bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
    NSData* key = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[2]]];
    assert(bundle && key && key.length && key.length <= 256);
    NSString* name = [[[NSString alloc] initWithData:key encoding:NSASCIIStringEncoding] autorelease];
    assert([name hasPrefix:@"TcidAssets/"] && ![name containsString:@".."]);
    NSError* error = nil;
    PomletAssetCatalog* catalog = [PomletAssetCatalog catalogAtURL:[bundle URLForResource:@"Assets" withExtension:@"car"] error:&error];
    assert(catalog && !error);

    const unsigned sizes[] = {32, 80};
    const char* hashes[] = {
        "e08a187cb2b48f0f45a4cfd0b3a7be47ddb8c056da1eb461c013edba78c0a929",
        "03047c2b96cbd695df8330925b417ad825ef8329fb8b40711c6758bc92871b3b"
    };
    for (unsigned i = 0; i < 2; ++i) {
        PomletCatalogRepresentation* rep = [catalog representationNamed:name scaleHundredths:100 * (i + 1) error:&error];
        assert(rep && !error && rep.scale == i + 1);
        assert(rep.pointSize.width == (i ? 40 : 32) && rep.pointSize.height == rep.pointSize.width);
        assert(CGImageGetWidth(rep.image) == sizes[i] && CGImageGetHeight(rep.image) == sizes[i]);
        CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(rep.image));
        assert(data && CFDataGetLength(data) == sizes[i] * sizes[i] * 4);
        char hash[65];
        digest(CFDataGetBytePtr(data), CFDataGetLength(data), hash);
        assert(!strcmp(hash, hashes[i]));
        CFRelease(data);
    }

    NSImage* image = [[bundle imageForResource:name] copy];
    assert(image && image.size.width == 32 && image.size.height == 32 && !image.isTemplate);
    assert(image.representations.count == 2);
    for (unsigned i = 0; i < 2; ++i) {
        NSImageRep* rep = [image.representations objectAtIndex:i];
        assert(rep.pixelsWide == sizes[i] && rep.pixelsHigh == sizes[i]);
        assert(rep.size.width == (i ? 40 : 32) && rep.size.height == rep.size.width);
    }
    [pool drain];

    pool = [NSAutoreleasePool new];
    unsigned char pixels[32 * 32 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(pixels, 32, 32, 8, 128, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    assert(context);
    [NSGraphicsContext saveGraphicsState];
    @try {
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
        [image drawInRect:NSMakeRect(0, 0, 32, 32) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    } @finally {
        [NSGraphicsContext restoreGraphicsState];
    }
    CGContextRelease(context);
    char hash[65];
    digest(pixels, sizeof(pixels), hash);
    assert(!strcmp(hash, hashes[0]));
    [image release];
    [pool drain];
    puts("FOLDER CONSUMER PASS global32 per-rep32+40 native4096+25600 source-sha exact1xRGBA copy-pool-lifetime 2x-selection-separate");
    return 0;
}
