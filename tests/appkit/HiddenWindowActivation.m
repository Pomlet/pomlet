#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface NSWindow (OwnedActivation)
- (void)platformWindowActivated:(id)window displayIfNeeded:(BOOL)display;
@end
@interface NSApplication (OwnedActivation)
- (void)_setKeyWindow:(NSWindow *)window;
@end

// Exercise the real activation handler without mapping a native test window.
@interface ActivationWindow : NSWindow {
@public
    BOOL visible;
    unsigned promotions, displays;
}
@end
@implementation ActivationWindow
- (BOOL)isVisible { return visible; }
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
- (void)makeKeyWindow { promotions++; }
- (void)displayIfNeeded { displays++; }
- (void)update {}
@end

int main(void) { @autoreleasepool {
    NSApplication *app = [NSApplication sharedApplication];
    ActivationWindow *window = [[ActivationWindow alloc]
        initWithContentRect:NSMakeRect(0,0,80,60) styleMask:NSWindowStyleMaskBorderless
        backing:NSBackingStoreBuffered defer:YES];
    [window platformWindowActivated:nil displayIfNeeded:YES];
    fprintf(stderr,"hidden activation promotions=%u displays=%u\n",window->promotions,window->displays);
    assert(window->promotions == 0 && window->displays == 0);
    assert(app.keyWindow != window);

    window->visible = YES;
    [window platformWindowActivated:nil displayIfNeeded:YES];
    assert(window->promotions == 1 && window->displays == 1);
    assert(app.keyWindow == window);
    [app _setKeyWindow:nil];
    window->visible = NO;
    [window release];
    puts("PASS hidden activation ignored; visible activation preserved");
    return 0;
} }
