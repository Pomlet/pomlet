// kCGLCPSurfaceOpacity: a context reads back 1 (opaque) by default and reads
// back 0 or 1 after CGLSetParameter sets it, as CGLTypes.h documents.
#include <OpenGL/OpenGL.h>
#include <stdio.h>

int main(void)
{
	CGLContextObj ctx = NULL;
	if (CGLCreateContext(NULL, NULL, &ctx) != kCGLNoError) { printf("SKIP\n"); return 0; }
	int failures = 0;
	GLint value = -1;

	if (CGLGetParameter(ctx, kCGLCPSurfaceOpacity, &value) != kCGLNoError || value != 1) {
		printf("FAIL: default opacity %d\n", value);
		failures++;
	}

	GLint transparent = 0;
	value = -1;
	if (CGLSetParameter(ctx, kCGLCPSurfaceOpacity, &transparent) != kCGLNoError
	    || CGLGetParameter(ctx, kCGLCPSurfaceOpacity, &value) != kCGLNoError || value != 0) {
		printf("FAIL: opacity after setting 0 reads %d\n", value);
		failures++;
	}

	GLint opaque = 1;
	value = -1;
	if (CGLSetParameter(ctx, kCGLCPSurfaceOpacity, &opaque) != kCGLNoError
	    || CGLGetParameter(ctx, kCGLCPSurfaceOpacity, &value) != kCGLNoError || value != 1) {
		printf("FAIL: opacity after setting 1 reads %d\n", value);
		failures++;
	}

	CGLDestroyContext(ctx);
	printf(failures ? "FAIL\n" : "PASS\n");
	return failures;
}
