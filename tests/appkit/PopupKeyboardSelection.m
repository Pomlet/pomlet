#import <AppKit/AppKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

@interface PopupChoice : NSObject
@property NSUInteger calls;
- (void)chosen:(id)sender;
@end
@implementation PopupChoice
- (void)chosen:(id)sender { ++_calls; }
@end

static void parkPointerOutside(void)
{
    // This fixture runs on its own Xvfb display; leave its pointer away from the menu.
    const char *privateDisplay = getenv("POMLET_PRIVATE_XVFB");
    assert(privateDisplay != NULL && strcmp(privateDisplay, "1") == 0);
    void *(*openDisplay)(const char *) = dlsym(RTLD_DEFAULT, "XOpenDisplay");
    unsigned long (*rootWindow)(void *) = dlsym(RTLD_DEFAULT, "XDefaultRootWindow");
    int (*warp)(void *, unsigned long, unsigned long, int, int, unsigned, unsigned, int, int) =
        dlsym(RTLD_DEFAULT, "XWarpPointer");
    int (*sync)(void *, int) = dlsym(RTLD_DEFAULT, "XSync");
    int (*closeDisplay)(void *) = dlsym(RTLD_DEFAULT, "XCloseDisplay");
    assert(openDisplay && rootWindow && warp && sync && closeDisplay);
    void *display = openDisplay(NULL);
    assert(display != NULL);
    warp(display, 0, rootWindow(display), 0, 0, 0, 0, 0, 0);
    sync(display, 0);
    closeDisplay(display);
}

static void track(NSPopUpButton *popup, NSArray *keys)
{
    for (NSString *key in keys.reverseObjectEnumerator) {
        NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:popup.window.windowNumber context:nil
            characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:0];
        [NSApp postEvent:event atStart:YES];
    }
    [popup performClick:nil];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 200, 300, 150)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(30, 60, 180, 24)
            pullsDown:NO];
        [popup addItemsWithTitles:@[@"First", @"Second", @"Third"]];
        PopupChoice *choice = [[PopupChoice alloc] init];
        popup.target = choice;
        popup.action = @selector(chosen:);
        [window.contentView addSubview:popup];
        [window makeKeyAndOrderFront:nil];
        parkPointerOutside();
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.1];
        while ([deadline timeIntervalSinceNow] > 0) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event != nil)
                [NSApp sendEvent:event];
        }
        NSString *down = [NSString stringWithFormat:@"%C", NSDownArrowFunctionKey];
        NSString *up = [NSString stringWithFormat:@"%C", NSUpArrowFunctionKey];
        [popup selectItemAtIndex:0];
        track(popup, @[down, @"\r"]);
        assert(popup.indexOfSelectedItem == 1 && choice.calls == 1);
        track(popup, @[down, @"\033"]);
        assert(popup.indexOfSelectedItem == 1);
        track(popup, @[up, @"\r"]);
        assert(popup.indexOfSelectedItem == 0);
        [window close];
        [choice release];
        [popup release];
        [window release];
        puts("POPUP KEYBOARD SELECTION PASS down+return+escape+up+pointer-outside");
    }
}
