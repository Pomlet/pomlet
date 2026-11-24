#import <AppKit/NSDisplay.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSWindow.h>
#import <CoreGraphics/CGWindow.h>
#import <Foundation/Foundation.h>
#import <OpenGL/OpenGL.h>
#import <objc/objc-internal.h>

#include <assert.h>
#include <stdlib.h>
#undef assert
#define assert(check) do { if (!(check)) { fprintf(stderr, "OWNERSHIP prerequisite line=%d expression=%s\n", __LINE__, #check); fflush(stderr); exit(91); } } while (0)
#include <stdio.h>
#include <unistd.h>
#include <stdint.h>
#include <X11/Xlib.h>

@interface NSDisplay (OwnedNativeConnection)
- (Display*)display;
@end

@interface CGWindow (OwnedNativeHandle)
- (Window)windowHandle;
@end

@interface NSThread (OwnedSharedDisplayControl)
- (void)setSharedObject:(id)object forClassName:(NSString*)name;
@end

static BOOL alive(id* slot)
{
    id value = objc_loadWeakRetained(slot);
    BOOL result = value != nil;
    [value release];
    return result;
}

int main(void)
{
    fprintf(stderr, "OWNERSHIP X11OwnerCycle start\n");
    alarm(15);
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    // NSWindow initialization creates NSApp, whose _display intentionally persists.
    // Establish that application-owned display first, then test a separate one.
    [NSApplication sharedApplication];
    [[NSThread currentThread] setSharedObject:nil forClassName:@"NSDisplay"];
    NSDisplay* original = [NSDisplay currentDisplay];
    id weak_original = nil;
    assert(objc_initWeak(&weak_original, original));

    NSWindow* delegate = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 16, 16)
              styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:YES];
    CGWindow* platform = [original newWindowWithDelegate:delegate];
    assert(platform);
    XWindowAttributes attributes;
    assert(XGetWindowAttributes([original display], [platform windowHandle], &attributes));
    assert(attributes.map_state == IsUnmapped);
    assert(CGLSetCurrentContext(NULL) == kCGLNoError);

    // Drop the thread's original display ownership, then create a different one.
    // The unmapped platform window must keep its creating connection alive.
    [[NSThread currentThread] setSharedObject:nil forClassName:@"NSDisplay"];
    assert(alive(&weak_original));
    NSDisplay* replacement = [NSDisplay currentDisplay];
    assert(replacement != original);

    [platform invalidate];
    [platform invalidate]; // explicit invalidation is idempotent
    [platform release];
    [delegate release];
    [pool drain];
    assert(!alive(&weak_original));
    objc_destroyWeak(&weak_original);

    // NSApp exists, but no ordering, focus, or mapped-window operation occurs.
    [[NSThread currentThread] setSharedObject:nil forClassName:@"NSDisplay"];
    puts("X11 OWNER CYCLE PASS creating_display_removal=1 repeated_invalidate=1 owner_released=1 unmapped=1");
    return 0;
}
