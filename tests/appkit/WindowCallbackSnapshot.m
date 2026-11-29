#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSApplication (SnapshotProbe)
- (void)_addWindow:(NSWindow *)window;
- (void)_checkForReleasedWindows;
- (void)_displayAllWindowsIfNeeded;
@end

static NSApplication *application;
static NSMutableArray *registry;
static NSMutableString *visits;
static NSUInteger deaths;
static BOOL mutate, fail, nested;
static id addedRecipient;

static void check(BOOL result, const char *message) {
    if (!result) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(1);
    }
}

// Callback recipients deliberately have no window or display backend. The
// application under test still runs its actual display/update/pruning methods.
@interface Recipient : NSObject {
    NSString *_name;
}
- (instancetype)initWithName:(NSString *)name;
@end

@implementation Recipient
- (instancetype)initWithName:(NSString *)name {
    self = [super init];
    _name = [name copy];
    return self;
}

- (void)visit {
    [visits appendString:_name];

    if ([_name isEqualToString:@"A"] && mutate) {
        mutate = NO;
        Recipient *added = [[Recipient alloc] initWithName:@"C"];
        [application _addWindow:(NSWindow *)added];
        addedRecipient = added;
        [application _checkForReleasedWindows];

        if (nested) {
            [visits appendString:@"["];
            [application updateWindows];
            [visits appendString:@"]"];
        }

        if (fail) {
            [NSException raise:@"OwnedCallbackException" format:@"owned"];
        }
    }
}

- (BOOL)isVisible { return YES; }

// Any other window query the application sends answers zero.
static long zero(id self, SEL _cmd) { return 0; }
+ (BOOL)resolveInstanceMethod:(SEL)selector {
    class_addMethod(self, selector, (IMP)zero, "q@:");
    return YES;
}
- (void)_layoutAndDisplayIfNeeded { [self visit]; }
- (void)update { [self visit]; }

- (void)dealloc {
    fprintf(stderr, "OWNED recipient dealloc %s\n", [_name UTF8String]);
    deaths++;
    [_name release];
    [super dealloc];
}
@end

static Recipient *setup(void) {
    [addedRecipient release];
    addedRecipient = nil;
    [registry removeAllObjects];
    [visits setString:@""];
    deaths = 0;
    fail = nested = NO;
    mutate = YES;

    Recipient *first = [[Recipient alloc] initWithName:@"A"];
    Recipient *last = [[Recipient alloc] initWithName:@"B"];
    [application _addWindow:(NSWindow *)first];
    [application _addWindow:(NSWindow *)last];
    [last release];
    return first;
}

static void broadcast(BOOL display) {
    if (display) {
        [application _displayAllWindowsIfNeeded];
    } else {
        [application updateWindows];
    }
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    // Bypass init, which intentionally creates the application's display. This
    // private implementation regression must not map windows or activate UI.
    application = [NSApplication alloc];
    registry = [NSMutableArray new];
    object_setIvar(application, class_getInstanceVariable([NSApplication class],
                                                        "_windows"), registry);
    NSApp = application;
    visits = [NSMutableString new];

    for (NSUInteger display = 0; display < 2; display++) {
        fprintf(stderr, "OWNED starting %s callback regression\n",
                display ? "display" : "update");
        Recipient *first = setup();
        @try {
            broadcast(display);
        } @catch (NSException *exception) {
            fprintf(stderr, "FAIL callback traversal raised %s\n",
                    [[exception name] UTF8String]);
            return 1;
        }

        check([visits isEqualToString:@"AB"], "initial recipients exactly once");
        check([registry count] == 3 && deaths == 0,
              "snapshotted B survives pruning during callback");
        [visits setString:@""];
        broadcast(display);
        check([visits isEqualToString:@"ABC"], "added C joins next pass");
        [addedRecipient release];
        addedRecipient = nil;
        [application _checkForReleasedWindows];
        check([registry count] == 1 && deaths == 2,
              "snapshot released after callback; B now pruned");
        [first release];

        first = setup();
        fail = YES;
        BOOL caught = NO;
        @try {
            broadcast(display);
        } @catch (NSException *exception) {
            caught = [[exception name] isEqualToString:@"OwnedCallbackException"];
        }
        check(caught, "callback exception propagated");
        [addedRecipient release];
        addedRecipient = nil;
        [application _checkForReleasedWindows];
        check([registry count] == 1 && deaths == 2,
              "exception releases snapshot recipient ownership");
        [first release];
        printf("PASS %s mutation and exception ownership\n",
               display ? "display" : "update");
    }

    Recipient *first = setup();
    nested = YES;
    broadcast(YES);
    check([visits isEqualToString:@"A[ABC]B"],
          "nested broadcast snapshots its own current recipients");
    [first release];
    [addedRecipient release];
    addedRecipient = nil;
    printf("PASS nested broadcast recipient order\n");

    [registry removeAllObjects];
    [visits release];
    [registry release];
    NSApp = nil;
    [application release];
    [pool release];
    return 0;
}
