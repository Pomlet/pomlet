// -[NSEvent charactersByApplyingModifiers:] (macOS 10.15): the characters a key event's key gives with
// the given modifier flags instead of the event's own, and NSInternalInconsistencyException for an
// event that is not a key event. What a letter or digit key gives depends on the keyboard layout, so
// those checks compare the key's own translations and hold on any Latin layout.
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
        NSString *letter = [a charactersByApplyingModifiers: 0];
        check([letter length] == 1 && [[letter lowercaseString] isEqualToString: letter],
              "the A key gives its lowercase letter");
        check([[a charactersByApplyingModifiers: NSEventModifierFlagShift] isEqualToString: [letter uppercaseString]],
              "the A key with Shift gives the uppercase letter");

        NSEvent *shiftedUp = keyEvent(NSEventTypeKeyUp, NSEventModifierFlagShift, @"A", 0);
        check([[shiftedUp charactersByApplyingModifiers: 0] isEqualToString: letter],
              "the event's own Shift does not apply");

        NSEvent *one = keyEvent(NSEventTypeKeyDown, 0, @"1", 18);
        NSString *digitKey = [one charactersByApplyingModifiers: 0];
        NSString *shiftedDigitKey = [one charactersByApplyingModifiers: NSEventModifierFlagShift];
        check([digitKey length] == 1 && [shiftedDigitKey length] == 1 && ![digitKey isEqualToString: shiftedDigitKey],
              "the 1 key gives another character with Shift");

        NSEvent *beyond = keyEvent(NSEventTypeKeyDown, 0, @"x", 200);
        check([[beyond charactersByApplyingModifiers: 0] isEqualToString: @""],
              "a key code no keyboard has gives no characters");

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

        printf("RESULT checks=8 failures=%d\n", failures);
    }
    return failures == 0 ? 0 : 1;
}
