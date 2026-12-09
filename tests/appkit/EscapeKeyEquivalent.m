// Escape pressed in a window goes first to a view whose key equivalent it is, such as a Cancel
// button, even when the first responder handles keys itself; only when no view takes it does the
// first responder get it. Other keys go to the first responder as before. A responder that
// interprets its keys turns Escape and Command-. into cancelOperation:, which travels up the
// responder chain (https://developer.apple.com/documentation/appkit/nsresponder/canceloperation(_:)).
#import <AppKit/AppKit.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

@interface KeyView : NSView
@property unsigned keys;
@end
@implementation KeyView
- (BOOL) acceptsFirstResponder {
    return YES;
}
- (void) keyDown: (NSEvent *) event {
    ++self.keys;
}
@end

// Interprets its keys as NSResponder's default keyDown: does not.
@interface InterpretingView : NSView
@end
@implementation InterpretingView
- (BOOL) acceptsFirstResponder {
    return YES;
}
- (void) keyDown: (NSEvent *) event {
    [self interpretKeyEvents: @[event]];
}
@end

// The view's superview, which handles the command for it.
@interface CancellingView : NSView
@property unsigned cancels;
@end
@implementation CancellingView
- (void) cancelOperation: (id) sender {
    ++self.cancels;
}
@end

// Handles Escape itself, then lets NSWindow have it as well.
@interface CancellingWindow : NSWindow
@property unsigned cancels;
@end
@implementation CancellingWindow
- (void) cancelOperation: (id) sender {
    ++self.cancels;
    [super cancelOperation: sender];
}
@end

@interface Target : NSObject
@property unsigned clicks;
@end
@implementation Target
- (void) cancel: (id) sender {
    ++self.clicks;
}
@end

static NSEvent *key(NSWindow *window, NSString *characters, NSEventModifierFlags flags) {
    return [NSEvent keyEventWithType: NSEventTypeKeyDown
                            location: NSZeroPoint
                       modifierFlags: flags
                           timestamp: 0
                        windowNumber: [window windowNumber]
                             context: nil
                          characters: characters
         charactersIgnoringModifiers: characters
                           isARepeat: NO
                             keyCode: 53];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 300, 200)
                                                       styleMask: NSWindowStyleMaskTitled
                                                         backing: NSBackingStoreBuffered
                                                           defer: YES];
        KeyView *view = [[[KeyView alloc] initWithFrame: NSMakeRect(0, 50, 300, 150)] autorelease];
        Target *target = [[[Target alloc] init] autorelease];
        NSButton *cancel = [NSButton buttonWithTitle: @"Cancel" target: target action: @selector(cancel:)];
        [cancel setFrame: NSMakeRect(10, 10, 80, 30)];
        [cancel setKeyEquivalent: @"\033"];
        [[window contentView] addSubview: view];
        [[window contentView] addSubview: cancel];
        [window makeFirstResponder: view];

        [window sendEvent: key(window, @"\033", 0)];
        check(target.clicks == 1, "Escape clicks the button whose key equivalent it is");
        check(view.keys == 0, "and the first responder does not get it");

        [window sendEvent: key(window, @"a", 0)];
        check(view.keys == 1, "another key goes to the first responder");

        [cancel setKeyEquivalent: @""];
        [window sendEvent: key(window, @"\033", 0)];
        check(target.clicks == 1 && view.keys == 2, "without such a view Escape goes to the first responder");

        CancellingView *container = [[[CancellingView alloc] initWithFrame: NSMakeRect(0, 0, 300, 50)] autorelease];
        InterpretingView *interpreting = [[[InterpretingView alloc] initWithFrame: NSMakeRect(0, 0, 300, 50)] autorelease];
        [container addSubview: interpreting];
        [[window contentView] addSubview: container];
        [window makeFirstResponder: interpreting];
        [window sendEvent: key(window, @"\033", 0)];
        check(container.cancels == 1, "an interpreted Escape sends cancelOperation: up the responder chain");

        [window sendEvent: key(window, @".", NSEventModifierFlagCommand)];
        check(container.cancels == 2, "so does Command-.");

        // QUIRK test: NSWindow implements cancelOperation: (see NSWindow.m).
        check([NSWindow instancesRespondToSelector: @selector(cancelOperation:)], "NSWindow responds to cancelOperation:");
        CancellingWindow *cancelling = [[CancellingWindow alloc] initWithContentRect: NSMakeRect(0, 0, 300, 200)
                                                                           styleMask: NSWindowStyleMaskTitled
                                                                             backing: NSBackingStoreBuffered
                                                                               defer: YES];
        InterpretingView *inside = [[[InterpretingView alloc] initWithFrame: NSMakeRect(0, 0, 300, 200)] autorelease];
        [[cancelling contentView] addSubview: inside];
        [cancelling makeFirstResponder: inside];
        [cancelling sendEvent: key(cancelling, @"\033", 0)];
        check(cancelling.cancels == 1, "a window subclass passes cancelOperation: to super");
    }
    printf("PASS EscapeKeyEquivalent (%u checks)\n", checks);
    return 0;
}
