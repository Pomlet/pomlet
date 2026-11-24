#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static NSString *const clipKey = @"NSViewClipsToBoundsKeyName";

@interface OverflowPaintView : NSView
@end
@implementation OverflowPaintView
- (void)drawRect:(NSRect)dirty {
    [[NSColor greenColor] setFill];
    NSRectFill(self.bounds);
}
@end

// Public archive substitution exercises the NSCustomView nib decoding path.
@interface ArchiveCustomView : NSView
@end
@implementation ArchiveCustomView
@end

@interface CustomViewArchive : NSObject <NSCoding>
@property NSInteger mode;
@property BOOL zeroHeight;
@end
@implementation CustomViewArchive
- (Class)classForKeyedArchiver { return NSClassFromString(@"NSCustomView"); }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:@"ArchiveCustomView" forKey:@"NSClassName"];
    [coder encodeRect:NSMakeRect(0, 0, 16, self.zeroHeight ? 0 : 16) forKey:@"NSFrame"];
    [coder encodeInt:256 forKey:@"NSvFlags"];
    if (self.mode >= 0)
        [coder encodeBool:self.mode != 0 forKey:clipKey];
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

static NSData *archiveObject(id object) {
    NSMutableData *bytes = [NSMutableData data];
    NSKeyedArchiver *coder = [[NSKeyedArchiver alloc] initForWritingWithMutableData:bytes];
    [coder encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
    [coder finishEncoding];
    return bytes;
}

static void checkOverflow(NSView *target, BOOL clipped) {
    unsigned char pixels[32 * 32 * 4];
    memset(pixels, 0, sizeof(pixels));
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef cg = CGBitmapContextCreate(pixels, 32, 32, 8, 32 * 4, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    assert(cg != NULL);
    NSGraphicsContext *graphics = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:NO];
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    root.clipsToBounds = YES;
    [root addSubview:target];
    OverflowPaintView *overflow = [[OverflowPaintView alloc] initWithFrame:NSMakeRect(20, 20, 8, 8)];
    [target addSubview:overflow];
    [root displayRectIgnoringOpacity:root.bounds inContext:graphics];
    unsigned green = 0;
    for (NSUInteger i = 0; i < 32 * 32; i++)
        green += pixels[i * 4] == 0 && pixels[i * 4 + 1] == 255 &&
                pixels[i * 4 + 2] == 0 && pixels[i * 4 + 3] == 255;
    assert(green == (clipped ? 0 : 64));
    CGContextRelease(cg);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        assert(argc == 1 || (argc == 3 &&
                (!strcmp(argv[1], "--write") || !strcmp(argv[1], "--read"))));
        BOOL write = argc == 3 && !strcmp(argv[1], "--write");
        BOOL read = argc == 3 && !strcmp(argv[1], "--read");
        NSString *folder = argc == 3 ? [NSString stringWithUTF8String:argv[2]] : nil;
        if (write) {
            NSError *error = nil;
            assert([[NSFileManager defaultManager] createDirectoryAtPath:folder
                    withIntermediateDirectories:YES attributes:nil error:&error]);
        }
        for (NSInteger custom = 0; custom <= 1; custom++) {
            for (NSInteger zero = 0; zero <= 1; zero++) {
                for (NSInteger mode = -1; mode <= 1; mode++) {
                    NSString *name = [NSString stringWithFormat:@"%ld-%ld-%ld.archive",
                            (long)custom, (long)zero, (long)mode];
                    NSString *path = [folder stringByAppendingPathComponent:name];
                    NSData *archive;
                    if (read) {
                        archive = [NSData dataWithContentsOfFile:path];
                    } else if (custom) {
                        CustomViewArchive *proxy = [CustomViewArchive new];
                        proxy.mode = mode;
                        proxy.zeroHeight = zero;
                        archive = archiveObject(proxy);
                    } else {
                        NSView *view = [[NSView alloc] initWithFrame:
                                NSMakeRect(0, 0, 16, zero ? 0 : 16)];
                        if (mode >= 0)
                            view.clipsToBounds = mode != 0;
                        archive = archiveObject(view);
                    }
                    assert(archive != nil);
                    NSError *error = nil;
                    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:archive
                            options:NSPropertyListImmutable format:NULL error:&error];
                    assert(plist != nil && error == nil);
                    BOOL foundKey = NO;
                    for (id object in [plist objectForKey:@"$objects"]) {
                        if (![object isKindOfClass:[NSDictionary class]])
                            continue;
                        id encoded = [object objectForKey:clipKey];
                        if (encoded != nil) {
                            foundKey = YES;
                            assert([encoded boolValue] == (mode == 1));
                        }
                    }
                    assert(foundKey == (custom ? mode >= 0 : mode == 1));
                    if (write)
                        assert([archive writeToFile:path atomically:YES]);
                    NSView *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
                    assert([decoded isKindOfClass:[NSView class]]);
                    BOOL expected = mode == 1;
                    assert(decoded.clipsToBounds == expected);
                    assert(decoded.frame.size.height == (zero ? 0 : 16));
                    checkOverflow(decoded, expected);
                    printf("ClippingArchiveRoundTrip PASS custom=%ld zero=%ld mode=%ld clip=%d\n",
                            (long)custom, (long)zero, (long)mode, decoded.clipsToBounds);
                }
            }
        }
    }
    return 0;
}
