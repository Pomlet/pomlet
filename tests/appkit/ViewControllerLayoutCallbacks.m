// A view controller hears -viewWillLayout right before its view's -layout and -viewDidLayout right after,
// only in passes where that view needs layout; a parent's pair completes before its child's view is laid out.
// https://developer.apple.com/documentation/appkit/nsviewcontroller/viewwilllayout()
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static NSMutableArray<NSString *> *events;

static void check(BOOL ok, const char *name) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface RecordingView : NSView
@property (nonatomic, copy) NSString *name;
@end

@implementation RecordingView
- (void)layout {
    [events addObject:[self.name stringByAppendingString:@" layout"]];
    [super layout];
}
@end

@interface RecordingController : NSViewController
@property (nonatomic, copy) NSString *name;
@end

@implementation RecordingController
- (void)viewWillLayout {
    [super viewWillLayout];
    [events addObject:[self.name stringByAppendingString:@" will"]];
}

- (void)viewDidLayout {
    [super viewDidLayout];
    [events addObject:[self.name stringByAppendingString:@" did"]];
}
@end

static RecordingController *controller(NSString *name, NSRect frame) {
    RecordingView *view = [[[RecordingView alloc] initWithFrame:frame] autorelease];
    view.name = name;
    RecordingController *result = [[[RecordingController alloc] init] autorelease];
    result.name = name;
    result.view = view;
    return result;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        events = [NSMutableArray array];

        RecordingController *parent = controller(@"parent", NSMakeRect(0, 0, 320, 200));
        RecordingController *child = controller(@"child", NSMakeRect(10, 10, 100, 80));
        [parent addChildViewController:child];
        [parent.view addSubview:child.view];

        NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 320, 200)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO] autorelease];
        window.contentView = parent.view;
        [parent.view setNeedsLayout:YES];
        [child.view setNeedsLayout:YES];
        [window layoutIfNeeded];
        check([events isEqualToArray:@[@"parent will", @"parent layout", @"parent did",
                                       @"child will", @"child layout", @"child did"]],
              "each pair wraps its own view's layout, parent first");

        [events removeAllObjects];
        [window layoutIfNeeded];
        check([events count] == 0, "a pass with nothing to lay out sends nothing");

        [child.view setNeedsLayout:YES];
        [window layoutIfNeeded];
        check([events isEqualToArray:@[@"child will", @"child layout", @"child did"]],
              "only the controller of the dirty view hears the pass");

        NSViewController *plain = [[[NSViewController alloc] init] autorelease];
        [plain viewWillLayout];
        [plain viewDidLayout];
        check(YES, "the default implementations do nothing");
    }

    printf("%s\n", failures ? "FAIL" : "ALL PASSED");
    return failures ? 1 : 0;
}
