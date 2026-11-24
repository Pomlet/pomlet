#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface LoadedController : NSViewController {
@public
    NSUInteger loads;
}
@end
@implementation LoadedController
- (void)loadView {
    loads++;
    self.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 50)] autorelease];
}
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "VIEW LOADED FAIL %s\n", message);
        exit(29);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        LoadedController *controller = [LoadedController new];
        check([controller respondsToSelector:@selector(isViewLoaded)], "loaded-view API exists");
        check(!controller.isViewLoaded && !controller.isViewLoaded && controller->loads == 0,
              "querying unloaded state does not create a view");
        NSView *loaded = controller.view;
        check(loaded != nil && controller.isViewLoaded && controller->loads == 1,
              "view access loads exactly once");
        controller.view = nil;
        check(!controller.isViewLoaded && controller->loads == 1, "clearing view resets loaded state");
        NSView *explicit = [[NSView alloc] initWithFrame:NSZeroRect];
        controller.view = explicit;
        [explicit release];
        check(controller.isViewLoaded && controller.view == explicit && controller->loads == 1,
              "explicit view assignment is loaded without invoking factory");
        [controller release];
        puts("VIEW LOADED PASS lazy query, loading, clearing and explicit assignment");
    }
    return 0;
}
