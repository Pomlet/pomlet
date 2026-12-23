// NSEvent adopts NSCopying: -copy of a keyboard, mouse or other event gives an event with the same
// type, location, modifier flags, timestamp and type-specific values, and the copy stays valid after
// the original is released.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;

static void check(BOOL condition, const char *what) {
    if (!condition) {
        fprintf(stderr, "EVENT COPY FAIL %s\n", what);
        failures++;
    }
}

static void checkCommon(NSEvent *original, NSEvent *copy, const char *what) {
    char label[128];

    snprintf(label, sizeof(label), "%s: copy exists", what);
    check(copy != nil, label);
    snprintf(label, sizeof(label), "%s: same type", what);
    check(copy.type == original.type, label);
    snprintf(label, sizeof(label), "%s: same location", what);
    check(NSEqualPoints(copy.locationInWindow, original.locationInWindow), label);
    snprintf(label, sizeof(label), "%s: same modifier flags", what);
    check(copy.modifierFlags == original.modifierFlags, label);
    snprintf(label, sizeof(label), "%s: same timestamp", what);
    check(copy.timestamp == original.timestamp, label);
}

int main(void) {
    @autoreleasepool {
        check([NSEvent conformsToProtocol:@protocol(NSCopying)], "NSEvent conforms to NSCopying");

        NSEvent *key = [[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSMakePoint(3, 4)
            modifierFlags:NSEventModifierFlagShift timestamp:12.5 windowNumber:0 context:nil
            characters:@"E" charactersIgnoringModifiers:@"e" isARepeat:YES keyCode:14] retain];
        NSEvent *keyCopy = [key copy];
        checkCommon(key, keyCopy, "key");
        [key release];
        check([keyCopy.characters isEqualToString:@"E"], "key: characters survive the original");
        check([keyCopy.charactersIgnoringModifiers isEqualToString:@"e"], "key: unmodified characters");
        check(keyCopy.keyCode == 14 && keyCopy.isARepeat, "key: key code and repeat");
        [keyCopy release];

        NSEvent *mouse = [[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(10, 20)
            modifierFlags:0 timestamp:7 windowNumber:0 context:nil eventNumber:5 clickCount:2
            pressure:1] retain];
        NSEvent *mouseCopy = [mouse copy];
        checkCommon(mouse, mouseCopy, "mouse");
        [mouse release];
        check(mouseCopy.clickCount == 2 && mouseCopy.eventNumber == 5, "mouse: click count and number");
        [mouseCopy release];

        NSEvent *other = [[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
            modifierFlags:0 timestamp:1 windowNumber:0 context:nil subtype:3 data1:11 data2:22] retain];
        NSEvent *otherCopy = [other copy];
        checkCommon(other, otherCopy, "other");
        [other release];
        check(otherCopy.subtype == 3 && otherCopy.data1 == 11 && otherCopy.data2 == 22, "other: subtype and data");
        [otherCopy release];
    }
    return failures == 0 ? 0 : 1;
}
