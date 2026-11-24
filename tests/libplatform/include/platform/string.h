#include <stddef.h>
void *_platform_memmove(void *, const void *, size_t);
void _platform_memset_pattern4(void *, const void *, size_t);
void _platform_memset_pattern8(void *, const void *, size_t);
void _platform_memset_pattern16(void *, const void *, size_t);
void *_platform_memset(void *, int, size_t);
