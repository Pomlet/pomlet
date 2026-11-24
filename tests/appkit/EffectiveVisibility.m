#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <objc/runtime.h>

@interface VisibilityView : NSView {
@public
    NSUInteger hides, unhides;
    NSView *hideDuringCallback;
}
@end

@implementation VisibilityView
- (void)viewDidHide {
    assert(self.isHiddenOrHasHiddenAncestor);
    ++hides;
    [hideDuringCallback setHidden:YES];
}
- (void)viewDidUnhide {
    assert(!self.isHiddenOrHasHiddenAncestor);
    ++unhides;
}
@end

static VisibilityView *newView(void) {
    return [[VisibilityView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        VisibilityView *root = newView(), *container = newView(), *leaf = newView();
        VisibilityView *hidden = newView(), *hiddenLeaf = newView();
        [root addSubview:container];
        [container addSubview:leaf];
        [hidden setHidden:YES];
        [hidden addSubview:hiddenLeaf];
        [root addSubview:hidden];
        root->hides = root->unhides = container->hides = container->unhides = 0;
        leaf->hides = leaf->unhides = hidden->hides = hidden->unhides = 0;
        hiddenLeaf->hides = hiddenLeaf->unhides = 0;

        [root setHidden:YES];
        BOOL ancestor = root->hides == 1 && container->hides == 1 && leaf->hides == 1 &&
            hidden->hides == 0 && hiddenLeaf->hides == 0;
        [root setHidden:YES];
        [leaf setHidden:YES];
        BOOL redundant = root->hides == 1 && leaf->hides == 1;
        [root setHidden:NO];
        BOOL retainedHidden = root->unhides == 1 && container->unhides == 1 &&
            leaf->unhides == 0 && hidden->unhides == 0 && hiddenLeaf->unhides == 0;
        [leaf setHidden:NO];
        BOOL direct = leaf->unhides == 1 && !leaf.isHiddenOrHasHiddenAncestor;

        [root setHidden:YES];
        [container removeFromSuperview];
        BOOL removal = !container.isHiddenOrHasHiddenAncestor &&
            container->unhides == 2 && leaf->unhides == 2;
        [root addSubview:container];
        BOOL insertion = container.isHiddenOrHasHiddenAncestor &&
            container->hides == 3 && leaf->hides == 3;
        [root setHidden:NO];
        BOOL restoration = container->unhides == 3 && leaf->unhides == 3;

        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:hidden];
        VisibilityView *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
        VisibilityView *decodedChild = [decoded.subviews objectAtIndex:0];
        decoded->hides = decoded->unhides = decodedChild->hides = decodedChild->unhides = 0;
        [decoded setHidden:NO];
        BOOL coding = decoded->unhides == 1 && decodedChild->unhides == 1;

        VisibilityView *reentrant = newView(), *target = newView();
        [reentrant addSubview:target];
        reentrant->hideDuringCallback = target;
        [reentrant setHidden:YES];
        [reentrant setHidden:NO];
        BOOL callbacks = reentrant->hides == 1 && reentrant->unhides == 1 &&
            target->hides == 1 && target->unhides == 0;
        [target setHidden:NO];
        callbacks &= target->unhides == 1;
        printf("Effective visibility: ancestor=%d redundant=%d retainedHidden=%d direct=%d removal=%d insertion=%d restoration=%d coding=%d callbacks=%d\n",
            ancestor, redundant, retainedHidden, direct, removal, insertion, restoration, coding, callbacks);
        printf("Visibility ABI: size=%lu liveResize=%ld autoresizing=%ld tag=%ld\n",
            (unsigned long)class_getInstanceSize([NSView class]),
            (long)ivar_getOffset(class_getInstanceVariable([NSView class], "_inLiveResize")),
            (long)ivar_getOffset(class_getInstanceVariable([NSView class], "_autoresizingMask")),
            (long)ivar_getOffset(class_getInstanceVariable([NSView class], "_tag")));

        unsigned count = 0;
        Ivar *ivars = class_copyIvarList([NSView class], &count);
        for (unsigned index = 0; index < count; ++index)
            fprintf(stderr, "Visibility ivar: %s %ld\n", ivar_getName(ivars[index]),
                (long)ivar_getOffset(ivars[index]));
        free(ivars);

        [root release];
        [container release];
        [leaf release];
        [hidden release];
        [hiddenLeaf release];
        [reentrant release];
        [target release];
        return ancestor && redundant && retainedHidden && direct && removal && insertion && restoration && coding && callbacks ? 0 : 1;
    }
}
