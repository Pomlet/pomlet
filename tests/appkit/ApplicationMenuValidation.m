#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static NSUInteger forwarded, actions, unrelatedActions, validations;
static NSInteger validationOverride = -1;

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "APPLICATION MENU VALIDATION FAIL %s\n", message);
        exit(21);
    }
}

@interface ValidationApplication : NSApplication
- (void)ownedCommand:(id)sender;
- (void)unrelatedCommand:(id)sender;
@end

@implementation ValidationApplication
- (void)ownedCommand:(id)sender {
    ++actions;
}

- (void)unrelatedCommand:(id)sender {
    ++unrelatedActions;
}

- (BOOL)respondsToSelector:(SEL)selector {
    if (selector == @selector(validateMenuItem:))
        return YES;

    return [super respondsToSelector:selector];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    if (selector == @selector(validateMenuItem:))
        return [NSMethodSignature signatureWithObjCTypes:"B@:@"];

    return [super methodSignatureForSelector:selector];
}

- (void)forwardInvocation:(NSInvocation *)invocation {
    ++forwarded;
    BOOL result = NO;
    [invocation setReturnValue:&result];
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
    ++validations;
    if (validationOverride >= 0)
        return validationOverride != 0;

    return [super validateUserInterfaceItem:item];
}
@end

int main(void) {
    @autoreleasepool {
        ValidationApplication *application = [ValidationApplication sharedApplication];
        for (NSString *command in @[@"ownedCommand:", @"unknownCommand:"]) {
            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Owned test"
                    action:NSSelectorFromString(command) keyEquivalent:@""];

            validationOverride = -1;
            validations = 0;
            check([application validateMenuItem:item], "default command validation");
            check(validations == 1, "menu delegates once to UI validation");

            for (NSInteger value = 0; value <= 1; ++value) {
                validationOverride = value;
                validations = 0;
                check([application validateMenuItem:item] == (value != 0),
                      "subclass validation result");
                check(validations == 1, "subclass validation called once");
            }

            [item release];
        }

        check(forwarded == 0, "validation must not enter command forwarding");
        check(actions == 0, "validation must not execute commands");

        validationOverride = -1;
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Owned menu"];
        for (NSString *command in @[@"unrelatedCommand:", @"ownedCommand:"]) {
            NSString *key = [command isEqualToString:@"ownedCommand:"] ? @"o" : @"a";
            NSMenuItem *item = [menu addItemWithTitle:@"Owned item"
                    action:NSSelectorFromString(command) keyEquivalent:key];
            [item setTarget:application];
            [item setKeyEquivalentModifierMask:NSEventModifierFlagCommand];
        }

        NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand
                timestamp:0 windowNumber:0 context:nil characters:@"o"
                charactersIgnoringModifiers:@"o" isARepeat:NO keyCode:31];
        check([menu performKeyEquivalent:event], "matching shortcut handled");
        check(actions == 1, "matching command executed once");
        check(unrelatedActions == 0, "nonmatching command only validated");
        check(forwarded == 0, "shortcut validation avoids forwarding");
        [menu release];

        puts("APPLICATION MENU VALIDATION PASS defaults, subclass, forwarding");
    }
    return 0;
}
