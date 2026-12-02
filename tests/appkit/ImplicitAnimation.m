#ifdef POMLET_OWNED_PROP
#import <Foundation/Foundation.h>
#import "NSAnimationContext.h"
#else
#import <AppKit/AppKit.h>
#endif
#include <assert.h>
#include <stdio.h>

static void checkProperty(NSAnimationContext *context) {
    assert(context != nil);
    fprintf(stderr, "IMPLICIT DEFAULT %d\n", (int)context.allowsImplicitAnimation);
    assert(!context.allowsImplicitAnimation);
    context.allowsImplicitAnimation = YES;
    assert(context.allowsImplicitAnimation);
    context.allowsImplicitAnimation = NO;
    assert(!context.allowsImplicitAnimation);
}

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    __block unsigned changesCalls = 0;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        checkProperty(context);
        changesCalls++;
    } completionHandler:nil];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        checkProperty(context);
        changesCalls++;
    }];
    assert(changesCalls == 2);

    [pool drain];
    puts("ImplicitAnimation PASS");
    return 0;
}
