// a font made from data has no name; a PDF context still encodes it once per size and draws it
// again without raising.
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

static size_t putBytes(void *info, const void *buffer, size_t count) {
    [(NSMutableData *) info appendBytes:buffer length:count];
    return count;
}

static void releaseInfo(void *info) {}

static NSUInteger occurrences(NSData *data, const char *text) {
    NSData *needle = [NSData dataWithBytes:text length:strlen(text)];
    NSUInteger count = 0;
    NSRange range = NSMakeRange(0, [data length]);
    for (;;) {
        NSRange found = [data rangeOfData:needle options:0 range:range];
        if (found.location == NSNotFound)
            return count;
        ++count;
        range = NSMakeRange(NSMaxRange(found), [data length] - NSMaxRange(found));
    }
}

int main(void) {
    @autoreleasepool {
        CTFontRef named = CTFontCreateWithName(CFSTR("Helvetica"), 12, NULL);
        NSURL *url = [(NSURL *) CTFontCopyAttribute(named, kCTFontURLAttribute) autorelease];
        CFRelease(named);
        NSData *bytes = [NSData dataWithContentsOfURL:url];
        check(bytes != nil, "font file read");

        CGDataProviderRef provider = CGDataProviderCreateWithCFData((CFDataRef) bytes);
        CGFontRef graphics = CGFontCreateWithDataProvider(provider);
        check(graphics != NULL, "font from data");
        CTFontRef font = CTFontCreateWithGraphicsFont(graphics, 12, NULL, NULL);
        CGGlyph glyphs[2];
        UniChar characters[2] = {'H', 'i'};
        check(CTFontGetGlyphsForCharacters(font, characters, glyphs, 2), "glyphs");

        NSMutableData *pdf = [NSMutableData data];
        CGDataConsumerCallbacks callbacks = {putBytes, releaseInfo};
        CGDataConsumerRef consumer = CGDataConsumerCreate(pdf, &callbacks);
        CGRect box = CGRectMake(0, 0, 100, 100);
        CGContextRef context = CGPDFContextCreate(consumer, &box, NULL);
        CGPDFContextBeginPage(context, NULL);
        BOOL raised = NO;
        @try {
            CGPoint positions[2] = {{10, 10}, {20, 10}};
            CTFontDrawGlyphs(font, glyphs, positions, 2, context);
            positions[0].y = positions[1].y = 40;
            CTFontDrawGlyphs(font, glyphs, positions, 2, context);
        } @catch (id exception) {
            raised = YES;
        }
        check(!raised, "drawing does not raise");
        CGPDFContextEndPage(context);
        CGPDFContextClose(context);
        CGContextRelease(context);
        CGDataConsumerRelease(consumer);

        check(occurrences(pdf, "/Subtype /TrueType") == 1, "font encoded once");
        CFRelease(font);
        CGFontRelease(graphics);
        CGDataProviderRelease(provider);
    }
    printf("PASS PDFDataFontOnce (%u checks)\n", checks);
    return 0;
}
