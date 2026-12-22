// Onyx2D hands the host FreeType the FC_FILE paths the host fontconfig reports. Opening one of
// them has to work from a Darling process; when it does not, every NSFont comes back nil and applications die on
// a nil attribute value.
// usage: run-darling-test --clang-flag=-Wl,/darwin-root/usr/lib/native/libFreeType.dylib
//        --clang-flag=-Wl,/darwin-root/usr/lib/native/libfontconfig.dylib tests/freetype-host-font-path.c
#include <stdio.h>
#include <string.h>

// The native wrappers export the host libraries' C API; the SDK has no FreeType or fontconfig headers.
typedef struct FcConfig FcConfig;
typedef struct FcPattern FcPattern;
typedef struct FcObjectSet FcObjectSet;
typedef struct { int nfont; int sfont; FcPattern** fonts; } FcFontSet;
FcConfig* FcInitLoadConfigAndFonts(void);
FcPattern* FcPatternCreate(void);
FcObjectSet* FcObjectSetBuild(const char* first, ...);
FcFontSet* FcFontList(FcConfig* config, FcPattern* pattern, FcObjectSet* objects);
int FcPatternGetString(const FcPattern* pattern, const char* object, int n, unsigned char** value);
int FT_Init_FreeType(void** library);
int FT_New_Face(void* library, const char* path, long index, void** face);
int FT_Done_Face(void* face);

int main(void)
{
	FcConfig* config = FcInitLoadConfigAndFonts();
	FcFontSet* fonts = config ? FcFontList(config, FcPatternCreate(), FcObjectSetBuild("file", (char*)0)) : NULL;
	if (fonts == NULL || fonts->nfont == 0) {
		printf("FAIL: the host fontconfig lists no fonts\n");
		return 1;
	}

	void* library = NULL;
	if (FT_Init_FreeType(&library) != 0) {
		printf("FAIL: FT_Init_FreeType\n");
		return 1;
	}

	unsigned char* file = NULL;
	if (FcPatternGetString(fonts->fonts[0], "file", 0, &file) != 0) {
		printf("FAIL: the first font has no file\n");
		return 1;
	}

	void* face = NULL;
	int error = FT_New_Face(library, (const char*)file, 0, &face);
	if (error != 0) {
		printf("FAIL: FT_New_Face(%s) = %d\n", file, error);
		return 1;
	}
	FT_Done_Face(face);

	printf("PASS: the host FreeType opens %s from fontconfig\n", file);
	return 0;
}
