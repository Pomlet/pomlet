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

/*
 * CGImage layer contents in the pixel layouts CGImageCreate accepts.
 *
 * A CGImage's rows are bytesPerRow apart, which may be more than width times
 * the pixel size; the bytes past each row are not part of the image. The
 * pixel layout follows from bitsPerPixel, bitsPerComponent and bitmapInfo.
 * Each case is a 6x6 image, the top three rows red and the bottom three
 * blue, whose row padding holds white bytes. It fills a 400x400 layer with
 * the resize gravity; the renderer must show red above blue, upright, with
 * no white anywhere.
 *
 * Needs OpenGL. No ARC.
 */
#define GL_GLEXT_PROTOTYPES 1
#define GL_SILENCE_DEPRECATION 1
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

@interface CARenderer (UpdateRect)
- (void)addUpdateRect:(CGRect)rect;
@end

#define SIZE 400
#define IMG 6

typedef struct {
	const char *name;
	size_t bitsPerPixel;
	size_t bytesPerRow;
	CGBitmapInfo info;
	// Byte offsets of red, green and blue in a pixel, and of alpha or -1.
	int r, g, b, a;
} Layout;

static const Layout layouts[] = {
	{ "RGBA, rows padded to 64 bytes", 32, 64, kCGImageAlphaPremultipliedLast, 0, 1, 2, 3 },
	{ "BGRA little-endian, rows padded to 32 bytes", 32, 32,
	  kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, 2, 1, 0, 3 },
	{ "ARGB big-endian, rows padded to 32 bytes", 32, 32,
	  kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Big, 1, 2, 3, 0 },
	{ "RGBX, rows padded to 32 bytes", 32, 32, kCGImageAlphaNoneSkipLast, 0, 1, 2, -1 },
	{ "RGB 24-bit, rows padded to 20 bytes", 24, 20, kCGImageAlphaNone, 0, 1, 2, -1 },
};

static CGLContextObj context;
static GLuint framebuffer;
static uint8_t pixels[SIZE * SIZE * 4];
static int failures;

static void watchdog(int sig)
{
	static const char msg[] = "FAIL: timed out\n";
	(void) sig;
	write(1, msg, sizeof(msg) - 1);
	_exit(1);
}

static void releaseBytes(void *info, const void *data, size_t size)
{
	(void) info;
	(void) size;
	free((void *) data);
}

static CGImageRef createImage(const Layout *layout)
{
	size_t length = layout->bytesPerRow * IMG;
	uint8_t *data = malloc(length);
	memset(data, 0xff, length);
	for (int y = 0; y < IMG; y++) {
		for (int x = 0; x < IMG; x++) {
			uint8_t *p = data + y * layout->bytesPerRow + x * (layout->bitsPerPixel / 8);
			BOOL top = y < IMG / 2;
			p[layout->r] = top ? 255 : 0;
			p[layout->g] = 0;
			p[layout->b] = top ? 0 : 255;
			if (layout->a >= 0)
				p[layout->a] = 255;
		}
	}
	CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, data, length, releaseBytes);
	CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
	CGImageRef image = CGImageCreate(IMG, IMG, 8, layout->bitsPerPixel, layout->bytesPerRow, space, layout->info,
	                                 provider, NULL, false, kCGRenderingIntentDefault);
	CGColorSpaceRelease(space);
	CGDataProviderRelease(provider);
	return image;
}

static BOOL setUpGL(void)
{
	CGLPixelFormatAttribute attributes[] = { 0 };
	CGLPixelFormatObj format = NULL;
	GLint screens = 0;
	if (CGLChoosePixelFormat(attributes, &format, &screens) != kCGLNoError || format == NULL)
		return NO;
	if (CGLCreateContext(format, NULL, &context) != kCGLNoError)
		return NO;
	CGLReleasePixelFormat(format);
	CGLSetCurrentContext(context);

	GLuint renderbuffer;
	glGenFramebuffers(1, &framebuffer);
	glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
	glGenRenderbuffers(1, &renderbuffer);
	glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
	glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8, SIZE, SIZE);
	glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);
	return glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
}

static BOOL anythingDrawn(void)
{
	for (int i = 0; i < SIZE * SIZE; i++)
		if (pixels[i * 4 + 3] > 128)
			return YES;
	return NO;
}

static void renderOnce(CALayer *root)
{
	glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
	glViewport(0, 0, SIZE, SIZE);
	glMatrixMode(GL_PROJECTION);
	glLoadIdentity();
	glOrtho(0, SIZE, 0, SIZE, -1, 1);
	glMatrixMode(GL_MODELVIEW);
	glLoadIdentity();
	glClearColor(0, 0, 0, 0);
	glClear(GL_COLOR_BUFFER_BIT);

	CARenderer *renderer = [CARenderer rendererWithCGLContext: context options: nil];
	[CATransaction flush];
	renderer.layer = root;
	renderer.bounds = CGRectMake(0, 0, SIZE, SIZE);
	[renderer beginFrameAtTime: CACurrentMediaTime() timeStamp: NULL];
	if ([renderer respondsToSelector: @selector(addUpdateRect:)])
		[renderer addUpdateRect: renderer.bounds];
	[renderer render];
	[renderer endFrame];
	renderer.layer = nil;
	glFinish();
	// Row 0 is y = 0, the bottom of the layer.
	glReadPixels(0, 0, SIZE, SIZE, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
}

static void render(CALayer *root)
{
	for (int attempt = 0; attempt < 20; attempt++) {
		[[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
		renderOnce(root);
		if (anythingDrawn())
			return;
	}
}

static BOOL isColour(const uint8_t *p, int r, int g, int b)
{
	return abs(p[0] - r) <= 8 && abs(p[1] - g) <= 8 && abs(p[2] - b) <= 8 && p[3] >= 247;
}

static void checkLayout(const Layout *layout)
{
	CGImageRef image = createImage(layout);
	if (image == NULL) {
		printf("FAIL: %s: CGImageCreate returned NULL\n", layout->name);
		failures++;
		return;
	}

	CALayer *root = [CALayer layer];
	root.anchorPoint = CGPointZero;
	root.frame = CGRectMake(0, 0, SIZE, SIZE);
	root.contents = (id) image;
	root.contentsGravity = kCAGravityResize;
	render(root);
	CGImageRelease(image);

	// Each image pixel covers about 67 layer pixels, so the centre of every
	// pixel cell is its colour even where the renderer filters linearly.
	int wrong = 0, whites = 0;
	for (int row = 0; row < IMG; row++) {
		for (int column = 0; column < IMG; column++) {
			int x = (2 * column + 1) * SIZE / (2 * IMG);
			int y = SIZE - 1 - (2 * row + 1) * SIZE / (2 * IMG);
			BOOL top = row < IMG / 2;
			if (!isColour(pixels + (y * SIZE + x) * 4, top ? 255 : 0, 0, top ? 0 : 255))
				wrong++;
		}
	}
	for (int i = 0; i < SIZE * SIZE; i++) {
		const uint8_t *p = pixels + i * 4;
		if (p[0] > 160 && p[1] > 160 && p[2] > 160)
			whites++;
	}

	if (wrong == 0 && whites == 0) {
		printf("PASS: %s\n", layout->name);
		return;
	}
	failures++;
	printf("FAIL: %s: %d of %d cells have the wrong colour, %d white pixels\n", layout->name, wrong, IMG * IMG,
	       whites);
}

int main(void)
{
	signal(SIGALRM, watchdog);
	alarm(55);

	NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
	if (!setUpGL()) {
		printf("FAIL: no offscreen OpenGL framebuffer\n");
		return 1;
	}

	for (size_t i = 0; i < sizeof(layouts) / sizeof(layouts[0]); i++)
		checkLayout(&layouts[i]);

	[pool release];
	printf("%s\n", failures == 0 ? "PASS" : "FAIL");
	return failures == 0 ? 0 : 1;
}
