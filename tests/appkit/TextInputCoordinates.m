#import <AppKit/AppKit.h>
#include <stdio.h>
#include <assert.h>
#include <stdlib.h>

static unsigned destroyedClients;

@interface DummyClient : NSObject <NSTextInputClient>
@property(retain) NSMutableArray *callbacks;
@property(assign) NSTextInputContext *context;
@property BOOL invalidateOnInsert;
@property NSUInteger queries;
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
    if (_invalidateOnInsert)
        [_context invalidateCharacterCoordinates];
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
- (NSRange)selectedRange { _queries++; return NSMakeRange(0, 0); }
- (NSRange)markedRange { _queries++; return NSMakeRange(NSNotFound, 0); }
- (BOOL)hasMarkedText { _queries++; return NO; }
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range actualRange:(NSRangePointer)actual {
    _queries++;
    if (actual != NULL)
        *actual = NSMakeRange(NSNotFound, 0);
    return nil;
}
- (NSArray *)validAttributesForMarkedText { _queries++; return @[]; }
- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual {
    _queries++;
    if (actual != NULL)
        *actual = range;
    return NSZeroRect;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)point { _queries++; return 0; }
@end

static NSEvent *key(NSEventType type, NSString *text, NSEventModifierFlags flags) {
    return [NSEvent keyEventWithType:type location:NSZeroPoint modifierFlags:flags
        timestamp:1234.125 windowNumber:0 context:nil characters:text
        charactersIgnoringModifiers:text isARepeat:NO keyCode:0];
}

int main(void) {
    @autoreleasepool {
        DummyClient *client = [[DummyClient alloc] init];
        NSTextInputContext *context;
        @autoreleasepool {
            context = [[NSTextInputContext alloc] initWithClient:client];
            assert(context && context.client == client);
            client.context = context;
            assert(NSTextInputContext.currentInputContext != context);
            puts("TEXT COORDINATES ENTER inactive-no-app-no-window");
            fflush(stdout);
            NSUInteger queries = client.queries;
            NSUInteger callbacks = client.callbacks.count;
            for (unsigned index = 0; index < 8; index++)
                [context invalidateCharacterCoordinates];
            assert(client.queries == queries && client.callbacks.count == callbacks);
            puts("TEXT COORDINATES INVALIDATE PASS no-client-callbacks");
            fflush(stdout);

            client.invalidateOnInsert = YES;
            assert([context handleEvent:key(NSEventTypeKeyDown, @"q", 0)]);
            NSString *inserted = [NSString stringWithFormat:@"insert:q:%lu:0", (unsigned long)NSNotFound];
            assert(client.callbacks.count == callbacks + 1 && [client.callbacks.lastObject isEqualToString:inserted]);
            client.invalidateOnInsert = NO;
            [context invalidateCharacterCoordinates];
            assert([context handleEvent:key(NSEventTypeKeyDown, @"\r", 0)]);
            assert(client.callbacks.count == callbacks + 2 && [client.callbacks.lastObject isEqualToString:@"command:insertNewline:"]);
            assert(context.client == client);
            puts("TEXT COORDINATES KEYBOARD PASS insertion-reentrance-command");
            fflush(stdout);
        }
        [client release];
        assert(destroyedClients == 1);
#ifdef POMLET_DARLING_INPUT
        assert(context.client == nil);
        [context invalidateCharacterCoordinates];
        assert(![context handleEvent:key(NSEventTypeKeyDown, @"q", 0)]);
        NSTextInputContext *empty = [[NSTextInputContext alloc] initWithClient:(id)nil];
        assert(empty && empty.client == nil);
        [empty invalidateCharacterCoordinates];
        [empty release];
        puts("TEXT COORDINATES DEAD CLIENT PASS zeroed-and-nil");
        fflush(stdout);
#endif
        [context release];
        assert(destroyedClients == 1);
        puts("TEXT COORDINATES PASS invalidation keyboard weak-ownership");
        fflush(stdout);
    }
    return 0;
}
