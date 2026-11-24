#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <assert.h>

@interface ActionOwner : NSObject
@property NSInteger calls;
- (BOOL)performAction;
- (BOOL)performAction:(NSAccessibilityCustomAction *)action;
@end
@implementation ActionOwner
- (BOOL)performAction { self.calls += 1; return YES; }
- (BOOL)performAction:(NSAccessibilityCustomAction *)action { self.calls += 10; return [action.name isEqualToString:@"Target action"]; }
@end

int main(void) {
    @autoreleasepool {
        __weak ActionOwner *handlerOwner;
        NSAccessibilityCustomAction *blockAction;
        @autoreleasepool {
            ActionOwner *owner = [ActionOwner new];
            handlerOwner = owner;
            NSMutableString *name = [NSMutableString stringWithString:@"Block action"];
            blockAction = [[NSAccessibilityCustomAction alloc] initWithName:name handler:^BOOL {
                owner.calls += 1;
                return YES;
            }];
            [name appendString:@" mutated"];
            assert([blockAction.name isEqualToString:@"Block action"]);
        }
        @autoreleasepool {
            assert(handlerOwner != nil);
            assert(blockAction.handler());
            assert(handlerOwner.calls == 1);
            blockAction.handler = ^BOOL { return NO; };
        }
        assert(handlerOwner == nil);
        assert(!blockAction.handler());
        blockAction.handler = nil;
        assert(blockAction.handler == nil);
        @autoreleasepool {
            ActionOwner *owner = [ActionOwner new];
            handlerOwner = owner;
            blockAction.handler = ^BOOL { owner.calls += 1; return YES; };
        }
        @autoreleasepool {
            assert(handlerOwner != nil);
            blockAction.handler = nil;
        }
        assert(handlerOwner == nil);
        printf("HANDLER_COPY_RETAIN_CLEAR PASS\n");

        __weak ActionOwner *weakTarget;
        NSAccessibilityCustomAction *targetAction;
        @autoreleasepool {
            ActionOwner *target = [ActionOwner new];
            weakTarget = target;
            targetAction = [[NSAccessibilityCustomAction alloc] initWithName:@"Target action" target:target selector:@selector(performAction:)];
            assert(targetAction.target == target);
            assert(targetAction.handler == nil);
            assert(targetAction.selector == @selector(performAction:));
            BOOL result = ((BOOL (*)(id, SEL, NSAccessibilityCustomAction *))objc_msgSend)(targetAction.target, targetAction.selector, targetAction);
            assert(result && target.calls == 10);
            targetAction.selector = @selector(performAction);
            result = ((BOOL (*)(id, SEL))objc_msgSend)(targetAction.target, targetAction.selector);
            assert(result && target.calls == 11);
        }
        assert(weakTarget == nil && targetAction.target == nil);
        printf("TARGET_WEAK_ZEROING_SELECTORS PASS\n");

        NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 120, 24)];
        assert(view.accessibilityCustomActions == nil);
        NSMutableArray *actions = [NSMutableArray arrayWithObject:blockAction];
        view.accessibilityCustomActions = actions;
        [actions addObject:targetAction];
        printf("VIEW_ARRAY_IDENTITY %d COUNT %lu\n", view.accessibilityCustomActions == actions, (unsigned long)view.accessibilityCustomActions.count);
        assert(view.accessibilityCustomActions == actions);
        assert(view.accessibilityCustomActions.count == 2);
        assert(view.accessibilityCustomActions[0] == blockAction);
        view.accessibilityCustomActions = nil;
        assert(view.accessibilityCustomActions == nil);
        printf("VIEW_ARRAY_RETAIN_CLEAR PASS\n");

        __weak ActionOwner *viewOwner;
        @autoreleasepool {
            ActionOwner *owner = [ActionOwner new];
            viewOwner = owner;
            NSAccessibilityCustomAction *action = [[NSAccessibilityCustomAction alloc] initWithName:@"Retained by view" handler:^BOOL {
                owner.calls += 1;
                return YES;
            }];
            view.accessibilityCustomActions = @[action];
        }
        @autoreleasepool {
            assert(viewOwner != nil);
            assert(view.accessibilityCustomActions[0].handler());
            assert(viewOwner.calls == 1);
            view.accessibilityCustomActions = nil;
        }
        assert(viewOwner == nil);
        printf("VIEW_HANDLER_OWNER_RELEASE PASS\n");
        printf("CUSTOM ACCESSIBILITY ACTIONS PASS\n");
        fflush(stdout);
    }
    return 0;
}
