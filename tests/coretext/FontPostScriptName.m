#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

static void checkFont(CTFontRef font, CFStringRef expectedName) {
    assert(font != NULL);
    CGFontRef graphics = CTFontCopyGraphicsFont(font, NULL);
    assert(graphics != NULL);
    CFStringRef full = CTFontCopyFullName(font);
    CFStringRef graphicsFull = CGFontCopyFullName(graphics);
    assert((full == NULL) == (graphicsFull == NULL));
    if (full != NULL)
        assert(CFEqual(full, graphicsFull));

    CFStringRef (*copyGraphicsPostScriptName)(CGFontRef) = dlsym(RTLD_DEFAULT, "CGFontCopyPostScriptName");
    assert(copyGraphicsPostScriptName != NULL);
    CFStringRef graphicsName = copyGraphicsPostScriptName(graphics);
    assert(graphicsName != NULL);
    if (expectedName != NULL)
        assert(CFEqual(graphicsName, expectedName));
    CFStringRef postscript = CTFontCopyPostScriptName(font);
    assert(postscript != NULL && CFEqual(postscript, graphicsName));
    CFRelease(graphicsName);
    if (full != NULL) CFRelease(full);
    if (graphicsFull != NULL) CFRelease(graphicsFull);
    CFRelease(postscript);
    CGFontRelease(graphics);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        // Query a standard font through both CoreText and AppKit.
        CTFontRef alias = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        checkFont(alias, NULL);
        CFRelease(alias);
        NSFont *appkit = [NSFont fontWithName:@"Helvetica" size:14];
        assert(appkit != nil);
        checkFont((CTFontRef)appkit, NULL);

        // A file-backed font has no requested name to echo. Supply a known font path and PostScript name.
        if (argc == 3) {
            NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
            assert(data != nil);
            CGDataProviderRef provider = CGDataProviderCreateWithCFData((CFDataRef)data);
            CGFontRef graphics = CGFontCreateWithDataProvider(provider);
            assert(graphics != NULL);
            CTFontRef font = CTFontCreateWithGraphicsFont(graphics, 14, NULL, NULL);
            checkFont(font, (CFStringRef)[NSString stringWithUTF8String:argv[2]]);
            CFRelease(font); CGFontRelease(graphics); CGDataProviderRelease(provider);
        }
        puts("PASS loaded-face PostScript identity for aliases, NSFont and optional file-backed font");
    }
    return 0;
}
