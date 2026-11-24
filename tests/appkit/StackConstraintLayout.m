#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface CountingStack : NSStackView
@property unsigned layouts;
@end
@implementation CountingStack
- (void)layout {
    ++_layouts;
    [super layout];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        CountingStack *stack = [[CountingStack alloc] initWithFrame:NSMakeRect(0, 0, 240, 80)];
        stack.alignment = NSLayoutAttributeTop;
        stack.spacing = 8;
        NSView *first = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *second = [[NSView alloc] initWithFrame:NSZeroRect];
        [stack addArrangedSubview:first];
        [stack addArrangedSubview:second];
        [NSLayoutConstraint activateConstraints:@[
            [stack.widthAnchor constraintEqualToConstant:240],
            [stack.heightAnchor constraintEqualToConstant:80],
            [first.widthAnchor constraintEqualToConstant:70],
            [first.heightAnchor constraintEqualToConstant:20],
            [second.widthAnchor constraintEqualToConstant:90],
            [second.heightAnchor constraintEqualToConstant:30]
        ]];

        [stack layoutSubtreeIfNeeded];
        printf("first=%g,%g second=%g,%g pending=%d layouts=%u\n",
            first.frame.size.width, first.frame.size.height,
            second.frame.size.width, second.frame.size.height,
            stack.needsLayout, stack.layouts);
        fflush(stdout);
        assert(NSEqualSizes(first.frame.size, NSMakeSize(70, 20)));
        assert(NSEqualSizes(second.frame.size, NSMakeSize(90, 30)));
        assert(!stack.needsLayout && !first.needsLayout && !second.needsLayout);
        unsigned layouts = stack.layouts;
        for (unsigned pass = 0; pass < 5; ++pass)
            [stack layoutSubtreeIfNeeded];
        assert(stack.layouts == layouts);
        assert(NSEqualSizes(first.frame.size, NSMakeSize(70, 20)));
        assert(NSEqualSizes(second.frame.size, NSMakeSize(90, 30)));
        [first release];
        [second release];
        [stack release];
        puts("STACK CONSTRAINT LAYOUT PASS required sizes and idle convergence");
    }
}
