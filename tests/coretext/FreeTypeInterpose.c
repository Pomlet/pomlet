#include <stdio.h>
// ABI declarations from FreeType ft types: opaque pointers, signed int error,
// and signed long face index. No FreeType implementation is linked here.
typedef struct FT_LibraryRec_ *FT_Library;
typedef struct FT_FaceRec_ *FT_Face;
typedef int FT_Error;
typedef long FT_Long;

#ifdef POMLET_INTERPOSE_INIT
FT_Error FT_Init_FreeType(FT_Library *library) {
    *library = NULL;
    fprintf(stderr, "OWNED FT_Init_FreeType INTERPOSE\n");
    return 1337;
}
#else
FT_Error FT_New_Face(FT_Library library, const char *path,
                     FT_Long index, FT_Face *face) {
    (void)library;
    (void)path;
    (void)index;
    *face = NULL;
    fprintf(stderr, "OWNED FT_New_Face INTERPOSE\n");
    return 1;
}
#endif
