#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "KEYBOARD METADATA FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        const NSEventType types[] = { NSEventTypeKeyDown, NSEventTypeKeyUp };
        const NSTimeInterval timestamps[] = { 0, 1234.125 };

        for (NSUInteger typeIndex = 0; typeIndex < 2; typeIndex++) {
            for (NSUInteger timeIndex = 0; timeIndex < 2; timeIndex++) {
                NSInteger windowNumber = timeIndex == 0 ? 0 : 73;
                BOOL repeat = typeIndex == 0;
                NSEvent *event = [NSEvent keyEventWithType:types[typeIndex]
                                                 location:NSMakePoint(12.5, 33.25)
                                            modifierFlags:NSEventModifierFlagShift
                                                timestamp:timestamps[timeIndex]
                                             windowNumber:windowNumber
                                                  context:nil
                                               characters:@"A"
                              charactersIgnoringModifiers:@"a"
                                                isARepeat:repeat
                                                  keyCode:42];
                check(event != nil, "factory result");
                printf("KEYBOARD METADATA case=%lu timestamp=%.9f window=%ld\n",
                       (unsigned long)(2 * typeIndex + timeIndex),
                       event.timestamp, (long)event.windowNumber);
                fflush(stdout);
                check(event.type == types[typeIndex], "event type");
                check(event.timestamp == timestamps[timeIndex], "supplied timestamp");
                check(event.windowNumber == windowNumber, "numeric window number");
                check(event.modifierFlags == NSEventModifierFlagShift, "modifiers");
                check(NSEqualPoints(event.locationInWindow, NSMakePoint(12.5, 33.25)),
                      "location");
                check([event.characters isEqualToString:@"A"], "characters");
                check([event.charactersIgnoringModifiers isEqualToString:@"a"],
                      "unmodified characters");
                check(event.isARepeat == repeat, "repeat flag");
                check(event.keyCode == 42, "key code");
            }
        }

        puts("KEYBOARD METADATA PASS cases=4");
    }
    return 0;
}
