// Copyright (C) 2026 Lubos Dolezel
//
// A context whose pixel format lacks kCGLPFADoubleBuffer draws into the front
// buffer, so glFlush() and glFinish() make the drawing visible (Apple Technical
// Q&A QA1158): on a window drawable each presents the frame, observed as
// kCGLWindowDidSwapNotification. With kCGLPFADoubleBuffer only CGLFlushDrawable
// presents, and a flush without a window drawable presents nothing.
#import <Cocoa/Cocoa.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/CGLInternal.h>
#import <OpenGL/gl.h>
#include <stdio.h>

@interface NSWindow (SubWindowFixture)
- (CGSubWindow *) _createSubWindowWithFrame: (CGRect) frame;
@end

static int g_posts;

static void observe(CFNotificationCenterRef center, void *observer, CFNotificationName name,
                    const void *object, CFDictionaryRef info)
{
	g_posts++;
}

static int failures;

static void expect(int condition, const char *what)
{
	printf("%s: %s\n", condition ? "PASS" : "FAIL", what);
	if (!condition)
		failures++;
}

// Attaches a context of the given format to the child window; NULL when the display offers none.
static CGLContextObj attachedContext(CGSubWindow *child, int doubleBuffered)
{
	CGLPixelFormatAttribute attributes[] = { kCGLPFAColorSize, 24, kCGLPFADoubleBuffer, 0 };
	if (!doubleBuffered)
		attributes[2] = 0;
	CGLPixelFormatObj format = NULL;
	GLint screens = 0;
	CGLContextObj ctx = NULL;
	if (child == nil || CGLChoosePixelFormat(attributes, &format, &screens) != kCGLNoError
	    || CGLCreateContext(format, NULL, &ctx) != kCGLNoError)
		return NULL;
	CGLReleasePixelFormat(format);
	CGLWindowRef window = CGLGetWindowForContext(ctx, [child nativeWindow]);
	if (window == NULL || CGLContextMakeCurrentAndAttachToWindow(ctx, window) != kCGLNoError)
		return NULL;
	return ctx;
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 100, 80)
		                                          styleMask:NSWindowStyleMaskTitled
		                                            backing:NSBackingStoreBuffered defer:NO];
		[w makeKeyAndOrderFront:nil];
		[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
		CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(), &g_posts, observe,
			kCGLWindowDidSwapNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

		// Each context gets its own child window, kept alive while it draws.
		CGSubWindow *singleChild = [w _createSubWindowWithFrame:CGRectMake(0, 0, 100, 80)];
		CGLContextObj single = attachedContext(singleChild, 0);
		if (single == NULL) { printf("SKIP\n"); return 0; }
		glClearColor(0, 1, 0, 1);
		glClear(GL_COLOR_BUFFER_BIT);
		g_posts = 0;
		glFlush();
		expect(g_posts == 1, "glFlush presents a single-buffered window drawable once");
		g_posts = 0;
		glFinish();
		expect(g_posts == 1, "glFinish presents a single-buffered window drawable once");
		g_posts = 0;
		expect(CGLFlushDrawable(single) == kCGLNoError && g_posts == 1,
			"CGLFlushDrawable on a single-buffered context presents once");
		CGLClearDrawable(single);
		g_posts = 0;
		glFlush();
		expect(g_posts == 0, "glFlush without a drawable presents nothing");
		CGLSetCurrentContext(NULL);

		CGSubWindow *doubleChild = [w _createSubWindowWithFrame:CGRectMake(0, 0, 100, 80)];
		CGLContextObj dbl = attachedContext(doubleChild, 1);
		if (dbl == NULL) { printf("SKIP\n"); return 0; }
		glClear(GL_COLOR_BUFFER_BIT);
		g_posts = 0;
		glFlush();
		glFinish();
		expect(g_posts == 0, "glFlush and glFinish leave a double-buffered drawable unpresented");
		expect(CGLFlushDrawable(dbl) == kCGLNoError && g_posts == 1, "CGLFlushDrawable presents a double-buffered drawable");

		printf(failures ? "FAILED %d\n" : "ALL PASSED\n", failures);
		return failures != 0;
	}
}
