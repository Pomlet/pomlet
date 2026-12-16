/*
 * This file is part of Darling.
 *
 * Copyright (C) 2026 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Darling is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with Darling.  If not, see <http://www.gnu.org/licenses/>.
 */

// The font "Arial Unicode MS". Since macOS 10.15 it is
// /System/Library/Fonts/Supplemental/Arial Unicode.ttf, and /Library/Fonts,
// otherwise left to the user's fonts, keeps only a link to it under its old
// path (https://www.macworld.com/article/3528553/font-chaos-in-macos-catalina-and-how-to-deal-with-it.html,
// https://discussions.apple.com/thread/251376147). Applications that bundle a
// font renderer open the old path themselves. Darling's stand-in has Arial's
// metrics but not its Unicode coverage, so only the names are checked.
//
// Usage: coretext_arial_unicode

#include <CoreText/CoreText.h>
#include <stdio.h>
#include <string.h>

static int g_failures;

#define CHECK(cond) do { if (!(cond)) { printf("FAIL %d: %s\n", __LINE__, #cond); g_failures++; } } while (0)

static int is(CFTypeRef value, const char *expected)
{
	char buffer[256];
	return value != NULL && CFGetTypeID(value) == CFStringGetTypeID() &&
		CFStringGetCString((CFStringRef) value, buffer, sizeof buffer, kCFStringEncodingUTF8) &&
		strcmp(buffer, expected) == 0;
}

static void checkFile(const char *path)
{
	// What a bundled renderer reads first: a TrueType font (sfnt version 1.0).
	unsigned char header[4] = { 0 };
	FILE *file = fopen(path, "rb");
	CHECK(file != NULL);
	if (file != NULL) {
		CHECK(fread(header, 1, sizeof header, file) == sizeof header);
		fclose(file);
	}
	CHECK(memcmp(header, "\0\1\0\0", 4) == 0);

	CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *) path, strlen(path), false);
	CFArrayRef faces = CTFontManagerCreateFontDescriptorsFromURL(url);
	CFRelease(url);
	CHECK(faces != NULL && CFArrayGetCount(faces) == 1);
	if (faces != NULL && CFArrayGetCount(faces) > 0) {
		CTFontDescriptorRef face = (CTFontDescriptorRef) CFArrayGetValueAtIndex(faces, 0);
		CFTypeRef family = CTFontDescriptorCopyAttribute(face, kCTFontFamilyNameAttribute);
		CFTypeRef ps = CTFontDescriptorCopyAttribute(face, kCTFontNameAttribute);
		CHECK(is(family, "Arial Unicode MS"));
		CHECK(is(ps, "ArialUnicodeMS"));
		if (family) CFRelease(family);
		if (ps) CFRelease(ps);
	}
	if (faces) CFRelease(faces);
}

int main(void)
{
	checkFile("/System/Library/Fonts/Supplemental/Arial Unicode.ttf");
	checkFile("/Library/Fonts/Arial Unicode.ttf");

	CTFontRef font = CTFontCreateWithName(CFSTR("ArialUnicodeMS"), 12, NULL);
	CHECK(font != NULL);
	if (font != NULL) {
		CFStringRef family = CTFontCopyFamilyName(font);
		CHECK(is(family, "Arial Unicode MS"));
		if (family) CFRelease(family);
		CFRelease(font);
	}

	printf(g_failures == 0 ? "PASS\n" : "FAILED (%d)\n", g_failures);
	return g_failures != 0;
}
