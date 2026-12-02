#import <AppKit/AppKit.h>
#include <stdio.h>
#include <assert.h>
#include <stdlib.h>

static unsigned destroyedClients;

@interface DummyClient : NSObject <NSTextInputClient>
@property(retain) NSMutableArray *callbacks;
@end
@implementation DummyClient
- (instancetype)init {
    self = [super init];
    if (self != nil)
        _callbacks = [[NSMutableArray alloc] init];
    return self;
}
- (void)dealloc {
    destroyedClients++;
    [_callbacks release];
    [super dealloc];
}
- (void)insertText:(id)value replacementRange:(NSRange)range {
    NSString *text = [value isKindOfClass:[NSAttributedString class]] ? [value string] : value;
    [_callbacks addObject:[NSString stringWithFormat:@"insert:%@:%lu:%lu", text,
        (unsigned long)range.location, (unsigned long)range.length]];
}
- (void)doCommandBySelector:(SEL)selector {
    [_callbacks addObject:[@"command:" stringByAppendingString:NSStringFromSelector(selector)]];
}
- (void)setMarkedText:(id)value selectedRange:(NSRange)selection replacementRange:(NSRange)replacement {
    [_callbacks addObject:@"marked"];
}
- (void)unmarkText { [_callbacks addObject:@"unmark"]; }
- (NSRange)selectedRange { return NSMakeRange(0, 0); }
- (NSRange)markedRange { return NSMakeRange(NSNotFound, 0); }
- (BOOL)hasMarkedText { return NO; }
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range actualRange:(NSRangePointer)actual {
    if (actual != NULL)
        *actual = NSMakeRange(NSNotFound, 0);
    return nil;
}
- (NSArray *)validAttributesForMarkedText { return @[]; }
- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual {
    if (actual != NULL)
        *actual = range;
    return NSZeroRect;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)point { return 0; }
@end

static NSEvent *key(NSEventType type, NSString *text, NSEventModifierFlags flags) {
    return [NSEvent keyEventWithType:type location:NSZeroPoint modifierFlags:flags
        timestamp:1234.125 windowNumber:0 context:nil characters:text
        charactersIgnoringModifiers:text isARepeat:NO keyCode:0];
}

@interface LegacyClient : NSView <NSTextInput>
@property(retain) NSMutableArray *callbacks;
@end
@implementation LegacyClient
- (void)insertText:(id)value { [self.callbacks addObject:value]; }
- (void)doCommandBySelector:(SEL)selector {
    [self.callbacks addObject:[@"command:" stringByAppendingString:NSStringFromSelector(selector)]];
}
- (void)setMarkedText:(id)value selectedRange:(NSRange)range {}
- (void)unmarkText {}
- (BOOL)hasMarkedText { return NO; }
- (NSInteger)conversationIdentifier { return (NSInteger)self; }
- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range { return nil; }
- (NSRange)markedRange { return NSMakeRange(NSNotFound, 0); }
- (NSRange)selectedRange { return NSMakeRange(0, 0); }
- (NSRect)firstRectForCharacterRange:(NSRange)range { return NSZeroRect; }
- (NSUInteger)characterIndexForPoint:(NSPoint)point { return 0; }
- (NSArray *)validAttributesForMarkedText { return @[]; }
- (void)dealloc { [_callbacks release]; [super dealloc]; }
@end

@interface ModernView : NSView <NSTextInputClient>
@end
@implementation ModernView
- (void)insertText:(id)value replacementRange:(NSRange)range {}
- (void)doCommandBySelector:(SEL)selector {}
- (void)setMarkedText:(id)value selectedRange:(NSRange)selection replacementRange:(NSRange)replacement {}
- (void)unmarkText {}
- (NSRange)selectedRange { return NSMakeRange(0, 0); }
- (NSRange)markedRange { return NSMakeRange(NSNotFound, 0); }
- (BOOL)hasMarkedText { return NO; }
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range actualRange:(NSRangePointer)actual { return nil; }
- (NSArray *)validAttributesForMarkedText { return @[]; }
- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual { return NSZeroRect; }
- (NSUInteger)characterIndexForPoint:(NSPoint)point { return 0; }
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "TEXT INPUT CLIENT FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        DummyClient *first = [[DummyClient alloc] init];
        DummyClient *second = [[DummyClient alloc] init];
        NSTextInputContext *a;
        NSTextInputContext *b;
        @autoreleasepool {
            a = [[NSTextInputContext alloc] initWithClient:first];
            b = [[NSTextInputContext alloc] initWithClient:second];
            require(a.client == first && b.client == second && a != b, "distinct clients");
            NSArray *events = @[
                key(NSEventTypeKeyDown, @"q", 0),
                key(NSEventTypeKeyDown, @"\r", 0),
                key(NSEventTypeKeyDown, @"\x7f", 0),
                key(NSEventTypeKeyUp, @"q", 0),
                key(NSEventTypeKeyDown, @"s", NSEventModifierFlagCommand)
            ];
            NSString *inserted = [NSString stringWithFormat:@"insert:q:%lu:0", (unsigned long)NSNotFound];
            NSArray *expected = @[ inserted, @"command:insertNewline:", @"command:deleteBackward:",
                                   inserted, @"command:noop:" ];
            for (NSUInteger index = 0; index < events.count; index++) {
                [first.callbacks removeAllObjects];
                require([a handleEvent:events[index]], "event consumed after callback");
                if (first.callbacks.count != 1 ||
                    ![first.callbacks[0] isEqualToString:expected[index]]) {
                    fprintf(stderr, "event %lu expected=%s callbacks=%s\n",
                            (unsigned long)index, [expected[index] UTF8String],
                            [[first.callbacks description] UTF8String]);
                }
                require(first.callbacks.count == 1 &&
                        [first.callbacks[0] isEqualToString:expected[index]], "exact client callback");
            }
            require(second.callbacks.count == 0, "other client unchanged");
        }
        [first release];
        [second release];
        require(destroyedClients == 2, "contexts do not retain clients after pool drain");
#ifdef POMLET_DARLING_INPUT
        require(a.client == nil && b.client == nil, "dead clients safely zeroed");
        require(![a handleEvent:key(NSEventTypeKeyDown, @"q", 0)], "dead client does not consume");
#endif
        [a release];
        [b release];

        NSView *ordinary = [[NSView alloc] initWithFrame:NSZeroRect];
        ModernView *modern = [[ModernView alloc] initWithFrame:NSZeroRect];
        LegacyClient *legacy = [[LegacyClient alloc] initWithFrame:NSZeroRect];
        legacy.callbacks = [NSMutableArray array];
        @autoreleasepool {
            require(ordinary.inputContext == nil, "ordinary view context nil");
            NSTextInputContext *modernContext = modern.inputContext;
            NSTextInputContext *legacyContext = legacy.inputContext;
            require(modernContext != nil && modernContext.client == modern &&
                    modernContext == modern.inputContext, "modern view owns stable context");
            require(legacyContext != nil && legacyContext.client == (id)legacy &&
                    legacyContext == legacy.inputContext, "legacy view owns stable context");
            require([legacy.inputContext handleEvent:key(NSEventTypeKeyDown, @"q", 0)],
                    "legacy context insertion consumed");
            require(legacy.callbacks.count == 1 && [legacy.callbacks[0] isEqualToString:@"q"],
                    "legacy insertion callback");
        }
#ifdef POMLET_DARLING_INPUT
        [legacy.callbacks removeAllObjects];
        [legacy interpretKeyEvents:@[key(NSEventTypeKeyDown, @"q", 0),
                                      key(NSEventTypeKeyDown, @"\x01", 0),
                                      key(NSEventTypeKeyDown, @"\uf726", 0)]];
        require([legacy.callbacks isEqualToArray:@[@"q", @" ", @" "]], "legacy responder filtering");
#endif
        [ordinary release];
        [modern release];
        [legacy release];
        puts("TEXT INPUT CLIENT PASS callbacks ownership views legacy-filtering");
    }
    return 0;
}
