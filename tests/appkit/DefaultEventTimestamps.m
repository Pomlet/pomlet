#import <AppKit/AppKit.h>
#import <mach/mach_time.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>

// Existing Darling convenience constructors; not a native private-API oracle.
@interface NSEvent (PomletOwnedDefaultConstructors)
- (instancetype)initWithType:(NSEventType)type location:(NSPoint)location
               modifierFlags:(NSEventModifierFlags)flags window:(NSWindow *)window;
+ (instancetype)mouseEventWithType:(NSEventType)type location:(NSPoint)location
                    modifierFlags:(NSEventModifierFlags)flags window:(NSWindow *)window
                       clickCount:(NSInteger)count deltaX:(CGFloat)x deltaY:(CGFloat)y;
+ (instancetype)mouseEventWithType:(NSEventType)type location:(NSPoint)location
                    modifierFlags:(NSEventModifierFlags)flags window:(NSWindow *)window
                           deltaY:(CGFloat)y;
+ (instancetype)keyEventWithType:(NSEventType)type location:(NSPoint)location
                  modifierFlags:(NSEventModifierFlags)flags window:(NSWindow *)window
                     characters:(NSString *)characters charactersIgnoringModifiers:(NSString *)plain
                      isARepeat:(BOOL)repeat keyCode:(unsigned short)code;
@end

static void check(BOOL condition, const char *message)
{
    if (!condition) {
        fprintf(stderr, "DEFAULT EVENT TIMESTAMPS FAIL %s\n", message);
        exit(21);
    }
}

static double monotonicSeconds(mach_timebase_info_data_t info)
{
    return (double)mach_absolute_time() * (double)info.numer / (double)info.denom / 1e9;
}

int main(void)
{
    @autoreleasepool {
        mach_timebase_info_data_t info;
        check(mach_timebase_info(&info) == KERN_SUCCESS && info.numer && info.denom, "Mach timebase");
        const NSPoint location = NSMakePoint(12.5, 33.25);
        const NSEventType types[] = {NSEventTypeLeftMouseDown, NSEventTypeKeyDown,
            NSEventTypeScrollWheel, NSEventTypeMouseEntered};

        for (unsigned kind = 0; kind < 4; ++kind) {
            NSMutableString *characters = [NSMutableString stringWithString:@"Q"];
            NSEvent *event;
            const double before = monotonicSeconds(info);
            switch (kind) {
                case 0:
                    event = [NSEvent mouseEventWithType:types[kind] location:location
                        modifierFlags:NSEventModifierFlagShift window:nil clickCount:2 deltaX:1.5 deltaY:-2.5];
                    break;
                case 1:
                    event = [NSEvent keyEventWithType:types[kind] location:location
                        modifierFlags:NSEventModifierFlagShift window:nil characters:characters
                        charactersIgnoringModifiers:characters isARepeat:YES keyCode:42];
                    break;
                case 2:
                    event = [NSEvent mouseEventWithType:types[kind] location:location
                        modifierFlags:NSEventModifierFlagShift window:nil deltaY:3.125];
                    break;
                default:
                    event = [[[NSEvent alloc] initWithType:types[kind] location:location
                        modifierFlags:NSEventModifierFlagShift window:nil] autorelease];
                    break;
            }
            const double after = monotonicSeconds(info);
            check(event != nil, "default construction");
            const double timestamp = event.timestamp;
            printf("DEFAULT EVENT TIMESTAMPS case=%u before=%.9f timestamp=%.9f after=%.9f\n",
                kind, before, timestamp, after);
            fflush(stdout);
            check(isfinite(timestamp) && timestamp >= before - 1e-6 && timestamp <= after + 1e-6,
                "timestamp bracket +/-1 microsecond");
            check(event.type == types[kind] && NSEqualPoints(event.locationInWindow, location), "type/location");
            check(event.modifierFlags == NSEventModifierFlagShift && event.windowNumber == 0, "modifiers/window");
            if (kind == 0)
                check(event.clickCount == 2 && event.deltaX == 1.5 && event.deltaY == -2.5, "mouse fields");
            if (kind == 1) {
                [characters setString:@"changed"];
                check([event.characters isEqualToString:@"Q"] && [event.charactersIgnoringModifiers isEqualToString:@"Q"],
                    "copied keyboard characters");
                check(event.isARepeat && event.keyCode == 42, "keyboard fields");
            }
            if (kind == 2)
                check(event.deltaY == 3.125, "scroll delta");
        }

        NSEvent *explicit = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:location
            modifierFlags:NSEventModifierFlagShift timestamp:1234.125 windowNumber:17 context:nil
            eventNumber:-123 clickCount:2 pressure:0.625f];
        check(explicit.timestamp == 1234.125 && explicit.eventNumber == -123 && explicit.pressure == 0.625f,
            "explicit mouse metadata");
        check(explicit.windowNumber == 17 && explicit.clickCount == 2, "explicit mouse window/count");

        int marker = 42;
        NSEvent *tracking = [NSEvent enterExitEventWithType:NSEventTypeMouseEntered location:location
            modifierFlags:0 timestamp:0 windowNumber:19 context:nil eventNumber:901 trackingNumber:37 userData:&marker];
        check(tracking.timestamp == 0 && tracking.eventNumber == 901 && tracking.trackingNumber == 37 &&
            tracking.userData == &marker && tracking.windowNumber == 19, "explicit tracking metadata");
    }
    puts("DEFAULT EVENT TIMESTAMPS PASS mouse keyboard scroll base-tracking Mach-brackets explicit-metadata");
    return 0;
}
