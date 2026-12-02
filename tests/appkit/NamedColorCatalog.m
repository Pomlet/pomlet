// Public AppKit client of the installed FluentUI native color catalog; no JSON sidecar.
#import <AppKit/NSColor.h>
#import <AppKit/NSAppearance.h>
#import <AppKit/NSGraphicsContext.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void expectRGBA(NSColor *color, double red, double green, double blue, double alpha)
{
    assert(color != nil);
    CGFloat actualRed, actualGreen, actualBlue, actualAlpha;
    [color getRed:&actualRed green:&actualGreen blue:&actualBlue alpha:&actualAlpha];
    assert(isfinite(actualRed) && fabs(actualRed - red) < 0.000001);
    assert(isfinite(actualGreen) && fabs(actualGreen - green) < 0.000001);
    assert(isfinite(actualBlue) && fabs(actualBlue - blue) < 0.000001);
    assert(isfinite(actualAlpha) && fabs(actualAlpha - alpha) < 0.000001);
}

static void expectDraw(NSColor *color, unsigned char expected)
{
    unsigned char pixel[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    assert(context != NULL);
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
    [color setFill];
    CGContextFillRect(context, CGRectMake(0, 0, 1, 1));
    [NSGraphicsContext restoreGraphicsState];
    CGContextRelease(context);
    assert(abs((int)pixel[0] - expected) <= 1 && abs((int)pixel[1] - expected) <= 1 &&
           abs((int)pixel[2] - expected) <= 1 && pixel[3] == 255);
}

int main(int argc, const char **argv)
{
    assert(argc == 2); // Path to FluentUIResources-macos.bundle/Contents/Resources/Assets.car.
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSData *archive = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    assert(archive != nil);
    char pattern[] = "/tmp/pomlet-native-colors-XXXXXX";
    char *temporary = mkdtemp(pattern);
    assert(temporary != NULL);
    NSString *root = [NSString stringWithUTF8String:temporary];
    NSString *bundlePath = [root stringByAppendingPathComponent:@"Colors.bundle"];
    NSString *contents = [bundlePath stringByAppendingPathComponent:@"Contents"];
    NSString *resources = [contents stringByAppendingPathComponent:@"Resources"];
    assert([[NSFileManager defaultManager] createDirectoryAtPath:resources
            withIntermediateDirectories:YES attributes:nil error:NULL]);
    NSDictionary *info = @{ @"CFBundleIdentifier": @"org.pomlet.tests.native-colors", @"CFBundlePackageType": @"BNDL" };
    assert([info writeToFile:[contents stringByAppendingPathComponent:@"Info.plist"] atomically:YES]);
    NSBundle *bundle = [NSBundle bundleWithPath:bundlePath];
    assert(bundle != nil);
    NSString *catalogPath = [resources stringByAppendingPathComponent:@"Assets.car"];
    NSString *metadataPath = [resources stringByAppendingPathComponent:@"Assets.car.json"];
    assert(![[NSFileManager defaultManager] fileExistsAtPath:metadataPath]);

    __block NSColor *survivor = nil;
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
        assert([NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle] == nil);
        assert([archive writeToFile:catalogPath atomically:YES]);
        NSColor *border = [NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle];
        expectRGBA(border, 200.0 / 255, 200.0 / 255, 200.0 / 255, 1);
        survivor = [border retain];
        expectDraw(border, 200);
        [[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] performAsCurrentDrawingAppearance:^{
            expectRGBA(border, 110.0 / 255, 110.0 / 255, 110.0 / 255, 1);
            expectRGBA([NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle],
                       110.0 / 255, 110.0 / 255, 110.0 / 255, 1);
            expectDraw(border, 110);
            expectRGBA([border colorWithAlphaComponent:0.5],
                       110.0 / 255, 110.0 / 255, 110.0 / 255, 0.5);
        }];
        expectRGBA(border, 200.0 / 255, 200.0 / 255, 200.0 / 255, 1);
        expectRGBA([NSColor colorNamed:@"FluentColors/cornFlowerShade30" bundle:bundle],
                   44.0 / 255, 60.0 / 255, 133.0 / 255, 1);
        assert([NSColor colorNamed:@"cornFlowerShade30" bundle:bundle] == nil);
        assert([NSColor colorNamed:@"borderColor" bundle:bundle] == nil);
        assert([NSColor colorNamed:@"pomlet-missing-color" bundle:bundle] == nil);
        for (unsigned index = 0; index < 8; ++index)
            expectRGBA([NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle],
                       200.0 / 255, 200.0 / 255, 200.0 / 255, 1);

        NSData *invalid = [NSData dataWithBytes:"not-car" length:7];
        assert([invalid writeToFile:catalogPath atomically:YES]);
        assert([NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle] == nil);
        for (NSString *badJSON in @[@"{}", @"[null,17]", @"[{\"AssetType\":\"Color\",\"Name\":null,\"Color components\":[null,0,0,1]}]"]) {
            assert([badJSON writeToFile:metadataPath atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
            assert([NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle] == nil);
        }
        assert(unlink([metadataPath fileSystemRepresentation]) == 0);
        assert([archive writeToFile:catalogPath atomically:YES]);
        expectRGBA([NSColor colorNamed:@"AvatarView/borderColor" bundle:bundle],
                   200.0 / 255, 200.0 / 255, 200.0 / 255, 1);
        assert(unlink([catalogPath fileSystemRepresentation]) == 0);
        assert(unlink([[contents stringByAppendingPathComponent:@"Info.plist"] fileSystemRepresentation]) == 0);
        assert(rmdir([resources fileSystemRepresentation]) == 0);
        assert(rmdir([contents fileSystemRepresentation]) == 0);
        assert(rmdir([bundlePath fileSystemRepresentation]) == 0);
        assert(rmdir([root fileSystemRepresentation]) == 0);
    }];
    [pool drain];
    NSAutoreleasePool *survivalPool = [NSAutoreleasePool new];
    expectRGBA(survivor, 200.0 / 255, 200.0 / 255, 200.0 / 255, 1);
    [[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] performAsCurrentDrawingAppearance:^{
        expectRGBA(survivor, 110.0 / 255, 110.0 / 255, 110.0 / 255, 1);
        expectDraw(survivor, 110);
    }];
    [survivor release];
    [survivalPool drain];
    puts("NAMED COLOR CATALOG PASS exact-names native-RGBA light-dark-draw absent-retry replacement owned-color");
    return 0;
}
