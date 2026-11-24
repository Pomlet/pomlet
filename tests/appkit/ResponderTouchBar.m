#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface TouchBarResponder : NSResponder {
@public
    NSUInteger factoryCalls;
    BOOL emptyFactory;
}
@end
@implementation TouchBarResponder
- (NSTouchBar *)makeTouchBar {
    factoryCalls++;
    return emptyFactory ? nil : [[[NSTouchBar alloc] init] autorelease];
}
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "RESPONDER TOUCH BAR FAIL %s\n", message);
        exit(27);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSViewController *controller = [NSViewController new];
        check([controller respondsToSelector:@selector(touchBar)], "controller inherits touch bar API");
        check(controller.touchBar == nil && [controller makeTouchBar] == nil, "default controller has no touch bar");
        TouchBarResponder *responder = [TouchBarResponder new];
        check(responder->factoryCalls == 0, "factory is lazy");
        NSTouchBar *first = [responder.touchBar retain];
        check(first != nil && responder.touchBar == first && responder->factoryCalls == 1,
              "factory result is cached");
        NSTouchBar *explicit = [[NSTouchBar alloc] init];
        responder.touchBar = explicit;
        [explicit release];
        check(responder.touchBar == explicit && responder->factoryCalls == 1,
              "explicit value is retained and bypasses factory");
        responder.touchBar = nil;
        NSTouchBar *second = responder.touchBar;
        check(second != nil && second != first && responder->factoryCalls == 2, "nil resets lazy construction");
        responder->emptyFactory = YES;
        responder.touchBar = nil;
        check(responder.touchBar == nil && responder.touchBar == nil && responder->factoryCalls == 4,
              "nil factory can be queried again");
        [first release];
        [responder release];
        [controller release];
        puts("RESPONDER TOUCH BAR PASS inheritance, lazy factory, retention, reset and nil factory");
    }
    return 0;
}
