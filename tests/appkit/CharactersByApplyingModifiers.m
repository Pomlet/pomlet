// -[NSEvent charactersByApplyingModifiers:] (macOS 10.15): the characters a key event's key gives with
// the given modifier flags instead of the event's own, and NSInternalInconsistencyException for an
// event that is not a key event. Letters assume a US layout, the one the test displays use.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures = 0;

static void check(BOOL condition, const char *message) {
    printf("CHECK %s %s\n", condition ? "PASS" : "FAIL", message);
    if (!condition)
        failures++;
}

static NSEvent *keyEvent(NSEventType type, NSEventModifierFlags flags, NSString *characters, unsigned short keyCode) {
    return [NSEvent keyEventWithType: type
                            location: NSZeroPoint
                       modifierFlags: flags
                           timestamp: 0
                        windowNumber: 0
                             context: nil
                          characters: characters
         charactersIgnoringModifiers: [characters lowercaseString]
                           isARepeat: NO
                             keyCode: keyCode];
}

int main(void) {
    @autoreleasepool {
        NSEvent *escape = keyEvent(NSEventTypeKeyDown, 0, @"\x1b", 53);
        check([[escape charactersByApplyingModifiers: 0] isEqualToString: @"\x1b"], "Escape gives ESC");
        check([[escape charactersByApplyingModifiers: NSEventModifierFlagShift] isEqualToString: @"\x1b"],
              "Escape with Shift gives ESC");

        NSEvent *a = keyEvent(NSEventTypeKeyDown, 0, @"a", 0);
        check([[a charactersByApplyingModifiers: 0] isEqualToString: @"a"], "the A key gives a");
        check([[a charactersByApplyingModifiers: NSEventModifierFlagShift] isEqualToString: @"A"],
              "the A key with Shift gives A");

        NSEvent *shiftedUp = keyEvent(NSEventTypeKeyUp, NSEventModifierFlagShift, @"A", 0);
        check([[shiftedUp charactersByApplyingModifiers: 0] isEqualToString: @"a"],
              "the event's own Shift does not apply");

        NSEvent *one = keyEvent(NSEventTypeKeyDown, 0, @"1", 18);
        check([[one charactersByApplyingModifiers: NSEventModifierFlagShift] isEqualToString: @"!"],
              "the 1 key with Shift gives !");

        NSEvent *mouse = [NSEvent mouseEventWithType: NSEventTypeLeftMouseDown
                                            location: NSZeroPoint
                                       modifierFlags: 0
                                           timestamp: 0
                                        windowNumber: 0
                                             context: nil
                                         eventNumber: 0
                                          clickCount: 1
                                            pressure: 1];
        NSString *raised = nil;
        @try {
            [mouse charactersByApplyingModifiers: 0];
        } @catch (NSException *exception) {
            raised = [exception name];
        }
        check([raised isEqualToString: NSInternalInconsistencyException],
              "a mouse event raises NSInternalInconsistencyException");

        printf("RESULT checks=7 failures=%d\n", failures);
    }
    return failures == 0 ? 0 : 1;
}
