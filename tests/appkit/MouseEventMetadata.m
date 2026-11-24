#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#import <objc/runtime.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "MOUSE METADATA FAIL %s\n", message);
        exit(21);
    }
}

@interface OtherMouseReceiver : NSResponder {
@public
    NSEvent *received;
    SEL selector;
}
@end
@implementation OtherMouseReceiver
- (void)otherMouseDown:(NSEvent *)event { received = event; selector = _cmd; }
- (void)otherMouseUp:(NSEvent *)event { received = event; selector = _cmd; }
- (void)otherMouseDragged:(NSEvent *)event { received = event; selector = _cmd; }
@end

static void checkOtherMouseForwarding(void) {
    NSResponder *head = [NSResponder new];
    NSResponder *middle = [NSResponder new];
    OtherMouseReceiver *tail = [OtherMouseReceiver new];
    [head setNextResponder:middle];
    [middle setNextResponder:tail];
    SEL selectors[] = {@selector(otherMouseDown:), @selector(otherMouseUp:),
                       @selector(otherMouseDragged:)};
    const NSEventType types[] = {NSEventTypeOtherMouseDown, NSEventTypeOtherMouseUp,
                                NSEventTypeOtherMouseDragged};

    for (unsigned index = 0; index < 3; index++) {
        NSEvent *event = [NSEvent mouseEventWithType:types[index] location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0
            clickCount:1 pressure:0];
        tail->received = nil;
        [head performSelector:selectors[index] withObject:event];
        check(tail->received == event && sel_isEqual(tail->selector, selectors[index]),
              "other mouse events preserve selector and event through responders");
        [middle setNextResponder:nil];
        tail->received = nil;
        [head performSelector:selectors[index] withObject:event];
        check(tail->received == nil, "other mouse events terminate safely at chain end");
        [middle setNextResponder:tail];
    }

    [head release];
    [middle release];
    [tail release];
    puts("OTHER MOUSE FORWARDING PASS down+up+drag chain+nil");
}

int main(void) {
    @autoreleasepool {
        checkOtherMouseForwarding();
        const NSEventType mouseTypes[] = {
            NSEventTypeLeftMouseDown, NSEventTypeLeftMouseUp,
            NSEventTypeLeftMouseDragged
        };

        for (NSUInteger index = 0; index < 3; index++) {
            NSEvent *event = [NSEvent mouseEventWithType:mouseTypes[index]
                                              location:NSMakePoint(12.5, 33.25)
                                         modifierFlags:NSEventModifierFlagShift
                                             timestamp:1234.125 + index
                                          windowNumber:0
                                               context:nil
                                           eventNumber:-17 + (NSInteger)index
                                            clickCount:2
                                              pressure:0.625f];
            check(event != nil, "mouse factory");
            check(event.eventNumber == -17 + (NSInteger)index, "mouse event number");
            check(event.timestamp == 1234.125 + index, "mouse timestamp");
            check(event.pressure == 0.625f, "mouse pressure");
            check(event.clickCount == 2, "mouse click count");
            check(NSEqualPoints(event.locationInWindow, NSMakePoint(12.5, 33.25)),
                  "mouse location");
            check(event.modifierFlags == NSEventModifierFlagShift, "mouse modifiers");
        }

        const NSEventType trackingTypes[] = {
            NSEventTypeMouseEntered, NSEventTypeMouseExited
        };
        int marker = 42;

        for (NSUInteger index = 0; index < 2; index++) {
            NSEvent *event = [NSEvent enterExitEventWithType:trackingTypes[index]
                                                  location:NSMakePoint(4, 9)
                                             modifierFlags:0
                                                 timestamp:456.75 + index
                                              windowNumber:0
                                                   context:nil
                                               eventNumber:901 + (NSInteger)index
                                            trackingNumber:37
                                                  userData:&marker];
            check(event != nil, "tracking factory");
            check(event.eventNumber == 901 + (NSInteger)index, "tracking event number");
            check(event.timestamp == 456.75 + index, "tracking timestamp");
            check(event.trackingNumber == 37, "tracking number");
            check(event.userData == &marker, "tracking user data");
        }

        NSEvent *numbered = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                                             location:NSZeroPoint
                                        modifierFlags:0
                                            timestamp:789.5
                                         windowNumber:73
                                              context:nil
                                          eventNumber:88
                                           clickCount:1
                                             pressure:0.25f];
        check(numbered.windowNumber == 73, "numeric window number");
        check(numbered.eventNumber == 88, "numbered event metadata");

        printf("MOUSE METADATA PASS mouse=3 tracking=2 numbered=1\n");
    }
    return 0;
}
