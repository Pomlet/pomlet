#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

#ifdef POMLET_DARLING
static unsigned forwardingCalls;
static void (^expectedChanges)(NSAnimationContext *);

@interface AnimationForwardingProbe : NSAnimationContext
@end

@implementation AnimationForwardingProbe
+ (void)runAnimationGroup:(void (NS_NOESCAPE ^)(NSAnimationContext *))changes
        completionHandler:(void (^)(void))completion {
    forwardingCalls++;
    assert(changes == expectedChanges && completion == nil);
    [super runAnimationGroup:changes completionHandler:completion];
}
@end
#endif

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    __block unsigned changesCalls = 0;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        assert(context != nil);
        changesCalls++;
    }];
    assert(changesCalls == 1);

#ifdef POMLET_DARLING
    __block unsigned forwardedChanges = 0;
    void (^changes)(NSAnimationContext *) = ^(NSAnimationContext *context) {
        assert(context != nil);
        forwardedChanges++;
    };
    expectedChanges = changes;
    [AnimationForwardingProbe runAnimationGroup:changes];
    assert(forwardingCalls == 1 && forwardedChanges == 1);
    expectedChanges = nil;
#endif

    [pool drain];
    puts("AnimationGroup PASS");
    return 0;
}
