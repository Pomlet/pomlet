// Guest test: Menlo and Monaco, which every macOS since 10.6 ships, resolve through CoreText to a
// monospaced font, by name and by a family query whose family attribute is mandatory.
#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

static CGFloat advanceOf(CTFontRef font, UniChar character)
{
    CGGlyph glyph = 0;
    assert(CTFontGetGlyphsForCharacters(font, &character, &glyph, 1));

    CGSize advance;
    CTFontGetAdvancesForGlyphs(font, kCTFontOrientationHorizontal, &glyph, &advance, 1);
    return advance.width;
}

static void checkMonospacedByName(NSString *name)
{
    CTFontRef font = CTFontCreateWithName((CFStringRef) name, 12, NULL);
    assert(font != NULL);
    assert(CTFontGetSymbolicTraits(font) & kCTFontTraitMonoSpace);

    CGFloat narrow = advanceOf(font, 'i');
    assert(narrow > 0);
    assert(narrow == advanceOf(font, 'M'));
    assert(narrow == advanceOf(font, ' '));
    CFRelease(font);
}

static void checkMandatoryFamily(NSString *family)
{
    CTFontDescriptorRef query = CTFontDescriptorCreateWithAttributes(
            (CFDictionaryRef) @{ (id) kCTFontFamilyNameAttribute: family });
    NSSet *mandatory = [NSSet setWithObject: (id) kCTFontFamilyNameAttribute];
    NSArray *matches = (NSArray *) CTFontDescriptorCreateMatchingFontDescriptors(
            query, (CFSetRef) mandatory);
    assert(matches != nil);
    assert([matches count] > 0);

    for (id match in matches) {
        CTFontDescriptorRef descriptor = (CTFontDescriptorRef) match;
        NSURL *url = [(id) CTFontDescriptorCopyAttribute(descriptor, kCTFontURLAttribute) autorelease];
        assert([url isFileURL]);

        CTFontRef font = CTFontCreateWithFontDescriptor(descriptor, 12, NULL);
        assert(font != NULL);
        assert(CTFontGetSymbolicTraits(font) & kCTFontTraitMonoSpace);
        assert(advanceOf(font, 'i') == advanceOf(font, 'M'));
        CFRelease(font);
    }
    [matches release];
    CFRelease(query);
}

int main(void)
{
    @autoreleasepool {
        checkMonospacedByName(@"Menlo");
        checkMonospacedByName(@"Monaco");
        checkMandatoryFamily(@"Menlo");
        checkMandatoryFamily(@"Monaco");

        // A family that no macOS ships and no font has stays unmatched.
        CTFontDescriptorRef unknown = CTFontDescriptorCreateWithAttributes(
                (CFDictionaryRef) @{ (id) kCTFontFamilyNameAttribute: @"No Such Family 7f3a" });
        NSSet *mandatory = [NSSet setWithObject: (id) kCTFontFamilyNameAttribute];
        assert(CTFontDescriptorCreateMatchingFontDescriptors(unknown, (CFSetRef) mandatory) == NULL);
        CFRelease(unknown);
    }
    printf("ok\n");
    return 0;
}
