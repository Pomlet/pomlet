// An undo manager records per-action state: whether the action is discardable and user info values. The state
// belongs to the group the action was registered in, follows a nested group into its parent, moves to the redo
// side when the action is undone, and the close notification of a discardable group says so.
// https://developer.apple.com/documentation/foundation/undomanager/setactionisdiscardable(_:)
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void check(BOOL ok, const char *name) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface Counter : NSObject
@property (nonatomic, assign) NSUndoManager *undoManager;
@property (nonatomic) NSInteger value;
@end

@implementation Counter
- (void)add:(NSNumber *)amount {
    [[self.undoManager prepareWithInvocationTarget:self] add:@(-[amount integerValue])];
    self.value += [amount integerValue];
}
@end

static BOOL raises(void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        return [[exception name] isEqualToString:NSInternalInconsistencyException];
    }
    return NO;
}

int main(void) {
    @autoreleasepool {
        NSUndoManager *manager = [[[NSUndoManager alloc] init] autorelease];
        manager.groupsByEvent = NO;
        Counter *counter = [[[Counter alloc] init] autorelease];
        counter.undoManager = manager;
        NSMutableArray<NSDictionary *> *closed = [NSMutableArray array];
        id observer = [[NSNotificationCenter defaultCenter] addObserverForName:NSUndoManagerDidCloseUndoGroupNotification
            object:manager queue:nil usingBlock:^(NSNotification *note) {
                [closed addObject:note.userInfo ?: @{}];
            }];

        check(raises(^{ [manager setActionIsDiscardable:YES]; }), "action state needs an open group");
        check(raises(^{ [manager setActionUserInfoValue:@1 forKey:@"k"]; }), "action user info needs an open group");

        [manager beginUndoGrouping];
        [counter add:@1];
        [manager setActionIsDiscardable:YES];
        [manager setActionUserInfoValue:@"selection" forKey:@"kind"];
        [manager endUndoGrouping];
        check(manager.undoActionIsDiscardable, "the closed group's action is discardable");
        check([[manager undoActionUserInfoValueForKey:@"kind"] isEqual:@"selection"], "the undo action has its user info");
        check([closed count] == 1 && [closed[0][NSUndoManagerGroupIsDiscardableKey] boolValue],
              "the close notification reports a discardable group");

        [manager beginUndoGrouping];
        [counter add:@2];
        [manager beginUndoGrouping];
        [counter add:@3];
        [manager setActionIsDiscardable:YES];
        [manager setActionUserInfoValue:@"nested" forKey:@"kind"];
        [manager endUndoGrouping];
        [manager endUndoGrouping];
        check(!manager.undoActionIsDiscardable, "a group with a lasting change is not discardable");
        check([[manager undoActionUserInfoValueForKey:@"kind"] isEqual:@"nested"], "nested user info reaches the parent");
        check([closed count] == 2 && closed[1][NSUndoManagerGroupIsDiscardableKey] == nil,
              "the close notification of a lasting group has no discardable flag");
        check(manager.undoCount == 2 && manager.redoCount == 0, "two groups to undo");

        [manager undo];
        check(counter.value == 1, "undo reverts the nested changes");
        check(manager.undoCount == 1 && manager.redoCount == 1, "one group on each stack after undo");
        check(manager.undoActionIsDiscardable, "the remaining undo action is the discardable one");

        [[NSNotificationCenter defaultCenter] removeObserver:observer];
    }

    printf("%s\n", failures ? "FAIL" : "ALL PASSED");
    return failures ? 1 : 0;
}
