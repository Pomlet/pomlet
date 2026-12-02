#import <AppKit/AppKit.h>
#include <stdio.h>

@interface AppearanceController : NSViewController {
@public
    unsigned willAppear, didAppear, willDisappear, didDisappear;
    AppearanceController *insertDuringWill, *insertDuringDid;
}
@end

@implementation AppearanceController
- (void)loadView {
    self.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 80, 60)] autorelease];
}
- (void)viewWillAppear {
    willAppear++;
    AppearanceController *child = insertDuringWill;
    insertDuringWill = nil;
    if (child) [self.view addSubview:child.view];
}
- (void)viewDidAppear {
    didAppear++;
    AppearanceController *child = insertDuringDid;
    insertDuringDid = nil;
    if (child) [self.view addSubview:child.view];
}
- (void)viewWillDisappear { willDisappear++; }
- (void)viewDidDisappear { didDisappear++; }
@end

static BOOL counts(AppearanceController *controller, unsigned appearances, unsigned disappearances) {
    return controller->willAppear == appearances && controller->didAppear == appearances &&
        controller->willDisappear == disappearances && controller->didDisappear == disappearances;
}

int main(void) {
    @autoreleasepool {
        [[NSProcessInfo processInfo] setProcessName:@"PomletAppearanceFixture"];
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 320, 200)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        AppearanceController *root = [AppearanceController new];
        AppearanceController *initial = [AppearanceController new];
        AppearanceController *late = [AppearanceController new];
        [root.view addSubview:initial.view];
        [window setContentView:root.view];
        BOOL hidden = counts(root, 0, 0) && counts(initial, 0, 0);

        [window orderFront:nil];
        BOOL show = counts(root, 1, 0) && counts(initial, 1, 0);
        [root.view addSubview:late.view];
        BOOL insert = counts(late, 1, 0);
        [late.view removeFromSuperview];
        BOOL remove = counts(late, 1, 1);

        NSView *container = [[NSView alloc] initWithFrame:NSZeroRect];
        [container addSubview:late.view];
        [root.view addSubview:container];
        BOOL nested = counts(late, 2, 1);
        [window orderOut:nil];
        [window orderOut:nil];
        BOOL hide = counts(root, 1, 1) && counts(initial, 1, 1) && counts(late, 2, 2);
        [window orderFront:nil];
        BOOL reshow = counts(root, 2, 1) && counts(initial, 2, 1) && counts(late, 3, 2);

        [window orderOut:nil];
        AppearanceController *mutating = [AppearanceController new];
        AppearanceController *willChild = [AppearanceController new];
        AppearanceController *didChild = [AppearanceController new];
        mutating->insertDuringWill = willChild;
        mutating->insertDuringDid = didChild;
        [window setContentView:mutating.view];
        [window orderFront:nil];
        BOOL mutation = counts(mutating, 1, 0) && counts(willChild, 1, 0) && counts(didChild, 1, 0);
        printf("View appearance: hidden=%d show=%d insert=%d remove=%d nested=%d hide=%d reshow=%d mutation=%d\n",
               hidden, show, insert, remove, nested, hide, reshow, mutation);

        [window orderOut:nil];
        [container release];
        [window release];
        [late release];
        [initial release];
        [root release];
        [didChild release];
        [willChild release];
        [mutating release];
        return hidden && show && insert && remove && nested && hide && reshow && mutation ? 0 : 2;
    }
}
