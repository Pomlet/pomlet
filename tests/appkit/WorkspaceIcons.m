#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

static void require(BOOL condition, const char *reason) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", reason);
        exit(1);
    }
}

static uint64_t pixels(NSImage *image, const char *label) {
    uint64_t sum = 0;
    size_t visible = 0;
    size_t clear = 0;
    for (NSImageRep *rep in [image representations]) {
        require([rep isKindOfClass:[NSBitmapImageRep class]], "decoded bitmap representation");
        CGImageRef bitmap = [(NSBitmapImageRep *)rep CGImage];
        size_t width = CGImageGetWidth(bitmap);
        size_t height = CGImageGetHeight(bitmap);
        require(width > 0 && height > 0 && width <= 2048 && height <= 2048, "bounded image dimensions");
        uint8_t *rgba = calloc(width * height, 4);
        require(rgba != NULL, "pixel allocation");
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(rgba, width, height, 8, width * 4,
                                                    space, kCGImageAlphaPremultipliedLast);
        require(context != NULL, "bitmap context");
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), bitmap);
        for (size_t index = 0; index < width * height; index++) {
            if (rgba[index * 4 + 3] != 0)
                visible++;
            else
                clear++;
            for (size_t component = 0; component < 4; component++)
                sum += (uint64_t)rgba[index * 4 + component] * (component + 1);
        }
        CGContextRelease(context);
        CGColorSpaceRelease(space);
        free(rgba);
    }
    require(visible > 0, "visible icon pixels");
    printf("PIXELS %s reps=%lu visible=%zu clear=%zu digest=%llu\n", label,
           (unsigned long)[[image representations] count], visible, clear,
           (unsigned long long)sum);
    return sum;
}

static void check(NSWorkspace *workspace, NSString *identifier, NSString *fileType,
                  NSString *iconPath) {
    UTType *type = [UTType importedTypeWithIdentifier:identifier];
    require(type != nil && [[type identifier] isEqualToString:identifier], "genuine UTType identifier");
    NSImage *modern = [workspace iconForContentType:type];
    NSImage *legacy = [workspace iconForFileType:fileType];
    NSImage *reference = [[NSImage alloc] initWithContentsOfFile:iconPath];
    require(modern != nil && legacy != nil && reference != nil, "registered icon resolution");
    require(modern.size.width == 32 && modern.size.height == 32, "native workspace logical size");
    require(legacy.size.width == 32 && legacy.size.height == 32, "legacy workspace logical size");
    uint64_t expected = pixels(reference, "file-reference");
    require(pixels(modern, [identifier UTF8String]) == expected, "modern pixels match registered file");
    require(pixels(legacy, [fileType UTF8String]) == expected, "legacy pixels match registered file");
    printf("ICON %s PASS\n", [identifier UTF8String]);
}

int main(void) {
    @autoreleasepool {
        NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
        require([workspace respondsToSelector:@selector(iconForContentType:)], "modern workspace selector");
        NSString *resources = @"/Applications/Microsoft Word.app/Contents/Resources";
        check(workspace, @"org.openxmlformats.wordprocessingml.document", @"docx",
              [resources stringByAppendingPathComponent:@"WXBN.icns"]);
        check(workspace, @"com.microsoft.word.openxmlformats.wordprocessingml.document",
              @"com.microsoft.word.openxmlformats.wordprocessingml.document",
              [resources stringByAppendingPathComponent:@"WXBN.icns"]);
        check(workspace, @"com.microsoft.word.doc", @".doc",
              [resources stringByAppendingPathComponent:@"W8BN.icns"]);
        check(workspace, @"public.plain-text", @"public.plain-text",
              [resources stringByAppendingPathComponent:@"TEXT.icns"]);
        UTType *unknown = [UTType importedTypeWithIdentifier:@"org.pomlet.unknown-icon"];
        NSImage *fallback = [workspace iconForContentType:unknown];
        require(fallback != nil, "provisioned generic fallback");
        require(fallback.size.width == 32 && fallback.size.height == 32, "generic logical size");
        UTType *imageType = [UTType importedTypeWithIdentifier:@"public.png"];
        NSImage *imageFallback = [workspace iconForContentType:imageType];
        require(imageFallback != nil, "image type generic fallback");
        require(pixels(imageFallback, "image-generic") == pixels(fallback, "unknown-generic"),
                "image/unknown fallback use the real same generic resource");
        printf("GENERIC icon=%d\n", fallback != nil);
        if (fallback != nil)
            pixels(fallback, "generic");
        puts("WORKSPACE ICONS PASS");
    }
    return 0;
}
