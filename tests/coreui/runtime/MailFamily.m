#import "PomletAssetCatalog.h"
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonDigest.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void digest(CFDataRef data, char output[65])
{
    const CFIndex length = CFDataGetLength(data);
    assert(length > 0 && length <= 8192);
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(CFDataGetBytePtr(data), (CC_LONG)length, bytes);
    for (unsigned i = 0; i < sizeof(bytes); ++i)
        snprintf(output + 2 * i, 3, "%02x", bytes[i]);
}

int main(int argc, const char** argv)
{
    assert(argc == 3 || (argc == 4 && !strcmp(argv[3], "--family-only")));
    const BOOL familyOnly = argc == 4;
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    NSBundle* bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
    NSData* bytes = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[2]]];
    assert(bundle && bytes && [bytes length] && [bytes length] <= 256);
    NSString* name = [[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] autorelease];
    assert([name hasPrefix:@"TcidAssets/"] && ![name containsString:@".."]);
    NSURL* url = [bundle URLForResource:@"Assets" withExtension:@"car"];
    NSError* error = nil;
    PomletAssetCatalog* catalog = [PomletAssetCatalog catalogAtURL:url error:&error];
    assert(catalog && !error);
    static const char* hashes[] = {
        "9d2ba70fa0573820f2921a30ed9f40debe06a475ffcb2d4b2c6396c7375f7b94",
        "ff586cd4ca710aab8614c0eeeced5452b157df84a676da8f76da354a4a7b7384"
    };
    CGImageRef sources[2] = {NULL, NULL};
    for (unsigned index = 0; index < 2; ++index) {
        PomletCatalogRepresentation* value = [catalog representationNamed:name scaleHundredths:100 * (index + 1) error:&error];
        assert(value && !error && value.pointSize.width == 18 && value.pointSize.height == 18);
        assert(CGImageGetWidth(value.image) == 18 * (index + 1));
        assert(CGImageGetHeight(value.image) == 18 * (index + 1));
        assert(CGImageGetBitmapInfo(value.image) == kCGImageAlphaPremultipliedLast);
        assert(CGColorSpaceGetModel(CGImageGetColorSpace(value.image)) == kCGColorSpaceModelMonochrome);
        CFDataRef provider = CGDataProviderCopyData(CGImageGetDataProvider(value.image));
        assert(provider && CFDataGetLength(provider) == (index ? 2592 : 648));
        char hash[65];
        digest(provider, hash);
        assert(!strcmp(hash, hashes[index]));
        CFRelease(provider);
        sources[index] = CGImageRetain(value.image);
    }
    NSImage* image = [[bundle imageForResource:name] copy];
    assert(image && image.size.width == 18 && image.size.height == 18 && !image.isTemplate);
    assert(image.representations.count == 2);
    [pool drain];

    pool = [NSAutoreleasePool new];
    for (unsigned scale = 1; scale <= (familyOnly ? 1 : 2); ++scale) {
        const size_t width = 18 * scale;
        unsigned char pixels[36 * 36 * 4] = {0};
        unsigned char direct[36 * 36 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(pixels, width, width, 8, width * 4,
            space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        assert(context);
        CGContextRef plain = CGBitmapContextCreate(direct, width, width, 8, width * 4,
            space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        assert(plain);
        CGContextDrawImage(plain, CGRectMake(0, 0, width, width), sources[scale - 1]);
        CGContextRelease(plain);
        CGContextScaleCTM(context, scale, scale);
        [NSGraphicsContext saveGraphicsState];
        @try {
            [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
            [image drawInRect:NSMakeRect(0, 0, 18, 18) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
        } @finally {
            [NSGraphicsContext restoreGraphicsState];
        }
        CGContextRelease(context);
        unsigned partial = 0;
        for (unsigned offset = 3; offset < width * width * 4; offset += 4)
            partial += pixels[offset] > 0 && pixels[offset] < 255;

        CFDataRef rendered = CFDataCreate(NULL, pixels, width * width * 4);
        char hash[65];
        digest(rendered, hash);
        CFRelease(rendered);
        printf("MAIL RENDER scale=%u partial=%u sha256=%s\n", scale, partial, hash);
        CFDataRef directData = CFDataCreate(NULL, direct, width * width * 4);
        char directHash[65];
        digest(directData, directHash);
        CFRelease(directData);
        unsigned directPartial = 0, directAlpha = 0;
        unsigned long long directRGB = 0, wrappedRGB = 0;
        for (size_t i = 0; i < width * width; ++i) {
            directPartial += direct[4 * i + 3] > 0 && direct[4 * i + 3] < 255;
            directAlpha += direct[4 * i + 3] != 0;
            directRGB += direct[4 * i];
            wrappedRGB += pixels[4 * i];
        }
        printf("MAIL DIRECT scale=%u sha256=%s same=%d partial=%u alpha=%u rgbSum=%llu wrappedRGB=%llu\n", scale, directHash,
            !memcmp(pixels, direct, width * width * 4), directPartial, directAlpha, directRGB, wrappedRGB);
        assert(partial == (scale == 1 ? 211 : 592));
        assert(!memcmp(pixels, direct, width * width * 4));
        assert(!strcmp(hash, scale == 1 ?
            "4f58ada85c23f44fb20c4cca03e3e9f041580ebd17d072e6ae23ef1669fe3d68" :
            "7aff0a26cc0d2ee9c4e6925c67855d5a6f7788dd0c2b0f4b9097456bff3c6d72"));

    }
    CGImageRelease(sources[0]);
    CGImageRelease(sources[1]);
    [image release];
    [pool drain];
    puts(familyOnly ?
        "MAIL FAMILY PASS native648+2592 provider-sha metadata logical18 template0 exact1xRGBA copied-pool-survival 2x-render-pending" :
        "MAIL FAMILY SDK PASS native648+2592 provider-sha metadata logical18 template0 partial211+592 copied-pool-survival");
    return 0;
}
