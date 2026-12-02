#import <AppKit/AppKit.h>

static void check(BOOL value, NSString *reason) {
    if (!value) {
        fprintf(stderr, "TEXT STORAGE FAIL: %s\n", [reason UTF8String]);
        abort();
    }
}
@interface ValueOwner : NSObject {
    int *_destroyed;
}
- (id)initWithCounter:(int *)counter;
@end
@implementation ValueOwner
- (id)initWithCounter:(int *)counter { self = [super init]; _destroyed = counter; return self; }
- (void)dealloc { ++*_destroyed; [super dealloc]; }
@end
@interface EditObserver : NSObject {
@public
    NSUInteger events;
    NSUInteger willEvents;
    NSUInteger expectedLength;
    BOOL validating;
}
- (void)observe:(NSNotification *)notification;
@end
@implementation EditObserver
- (void)observe:(NSNotification *)notification {
    BOOL will = [notification.name isEqual:NSTextStorageWillProcessEditingNotification];
    if (validating) {
        NSTextStorage *storage = notification.object;
        check(expectedLength > 0, @"empty constructor emits no notifications");
        check(storage.editedMask == (NSTextStorageEditedAttributes | NSTextStorageEditedCharacters), @"constructor editing mask");
        check(NSEqualRanges(storage.editedRange, NSMakeRange(0, expectedLength)), @"constructor editing range");
        check(storage.changeInLength == (NSInteger)expectedLength, @"constructor change in length");
        check(storage.length == expectedLength, @"callback sees initialized string");
        check(will ? (willEvents == 0 && events == 0) : (willEvents == 1 && events == 0), @"will then did notification ordering");
    }
    if (will) ++willEvents; else ++events;
}
@end

static void beginConstruction(EditObserver *observer, NSUInteger length) {
    observer->events = 0;
    observer->willEvents = 0;
    observer->expectedLength = length;
    observer->validating = YES;
}
static void endConstruction(EditObserver *observer, NSTextStorage *storage) {
    observer->validating = NO;
    NSUInteger expected = storage.length == 0 ? 0 : 1;
    check(observer->events == expected && observer->willEvents == expected, @"native constructor notification counts");
    check(storage.editedMask == 0 && storage.changeInLength == 0, @"constructor clears editing bookkeeping");
    check(NSEqualRanges(storage.editedRange, NSMakeRange(NSNotFound, storage.length)), @"constructor post edited range");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        EditObserver *observer = [[EditObserver alloc] init];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:observer selector:@selector(observe:) name:NSTextStorageDidProcessEditingNotification object:nil];
        [center addObserver:observer selector:@selector(observe:) name:NSTextStorageWillProcessEditingNotification object:nil];
        NSMutableString *string = [NSMutableString stringWithString:@"😀é text"];
        NSMutableDictionary *attributes = [NSMutableDictionary dictionaryWithObject:@"first" forKey:@"PomletAttribute"];
        beginConstruction(observer, string.length);
        NSTextStorage *storage = [[NSTextStorage alloc] initWithString:string attributes:attributes];
        endConstruction(observer, storage);
        [string appendString:@" changed"];
        [attributes setObject:@"changed" forKey:@"PomletAttribute"];
        check([[storage string] isEqualToString:@"😀é text"], @"copy Unicode string");
        NSRange range;
        check([[[storage attributesAtIndex:0 effectiveRange:&range] objectForKey:@"PomletAttribute"] isEqual:@"first"], @"copy input attributes");
        check(range.location == 0 && range.length > 0 && NSMaxRange(range) <= [storage length], @"valid initial effective range");
        for (NSUInteger index = 0; index < [storage length]; ++index) {
            check([[[storage attributesAtIndex:index effectiveRange:NULL] objectForKey:@"PomletAttribute"] isEqual:@"first"], @"initial attributes cover Unicode text");
        }
        check([[storage layoutManagers] count] == 0, @"layout managers initialized");
        beginConstruction(observer, 0);
        NSTextStorage *empty = [[NSTextStorage alloc] initWithString:@"" attributes:attributes];
        endConstruction(observer, empty);
        beginConstruction(observer, 5);
        NSTextStorage *plain = [[NSTextStorage alloc] initWithString:@"plain" attributes:nil];
        endConstruction(observer, plain);
        beginConstruction(observer, 3);
        NSTextStorage *oneArgument = [[NSTextStorage alloc] initWithString:@"abc"];
        endConstruction(observer, oneArgument);
        [oneArgument release];
        beginConstruction(observer, 0);
        oneArgument = [[NSTextStorage alloc] initWithString:@""];
        endConstruction(observer, oneArgument);
        [oneArgument release];
        check([empty length] == 0, @"empty string");
        check([[plain attributesAtIndex:0 effectiveRange:NULL] objectForKey:@"PomletAttribute"] == nil, @"nil attributes omit user keys");
        beginConstruction(observer, 0);
        NSAttributedString *missing = nil;
        NSTextStorage *nilAttributed = [[NSTextStorage alloc] initWithAttributedString:missing];
        endConstruction(observer, nilAttributed);
        check([nilAttributed length] == 0, @"nil attributed string native behavior");
        for (NSUInteger variant = 0; variant < 2; ++variant) {
            BOOL threw = NO;
            NSString *nilString = nil;
            @try {
                NSTextStorage *invalid = variant ? [[NSTextStorage alloc] initWithString:nilString attributes:nil] : [[NSTextStorage alloc] initWithString:nilString];
                [invalid release];
            } @catch (NSException *exception) {
                threw = [exception.name isEqual:NSInvalidArgumentException];
            }
            check(threw, @"nil string rejects with native exception");
        }
        NSMutableAttributedString *source = [[NSMutableAttributedString alloc] initWithString:@"abcdef"];
        [source addAttribute:@"PomletAttribute" value:@"one" range:NSMakeRange(0, 2)];
        [source addAttribute:@"PomletAttribute" value:@"two" range:NSMakeRange(2, 4)];
        beginConstruction(observer, source.length);
        NSTextStorage *copied = [[NSTextStorage alloc] initWithAttributedString:source];
        endConstruction(observer, copied);
        NSAttributedString *emptySource = [[NSAttributedString alloc] initWithString:@""];
        beginConstruction(observer, 0);
        NSTextStorage *emptyCopy = [[NSTextStorage alloc] initWithAttributedString:emptySource];
        endConstruction(observer, emptyCopy);
        [emptySource release]; [emptyCopy release];
        check([[copied string] isEqualToString:[source string]], @"copy attributed string contents");
        check([[[copied attributesAtIndex:0 effectiveRange:NULL] objectForKey:@"PomletAttribute"] isEqual:@"one"], @"copy first attribute run");
        [source setAttributes:nil range:NSMakeRange(0, [source length])];
        check([[[copied attributesAtIndex:3 effectiveRange:&range] objectForKey:@"PomletAttribute"] isEqual:@"two"], @"attribute runs independent of source mutation");
        check(NSEqualRanges(range, NSMakeRange(2, 4)), @"preserve second run range");

        NSLayoutManager *layout = [[NSLayoutManager alloc] init];
        NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(300, 100)];
        [layout addTextContainer:container];
        [storage addLayoutManager:layout];
        check([layout textStorage] == storage && [[storage layoutManagers] count] == 1, @"layout manager attachment");
        [storage beginEditing];
        [storage replaceCharactersInRange:NSMakeRange(0, 2) withString:@"Z"];
        [storage endEditing];
        check([[storage string] hasPrefix:@"Zé"], @"Unicode edit preserves remaining UTF16 range");
        check(observer->events > 0, @"editing still emits notification");
        NSRange glyphs = [layout glyphRangeForTextContainer:container];
        check(glyphs.length > 0, @"layout consumes initialized text storage");
        [storage removeLayoutManager:layout];
        [container release]; [layout release];
        [center removeObserver:observer]; [observer release];
        [source release]; [copied release]; [storage release];
        [empty release]; [plain release]; [nilAttributed release];
        int destroyed = 0;
        NSTextStorage *retained;
        @autoreleasepool {
            ValueOwner *owner = [[ValueOwner alloc] initWithCounter:&destroyed];
            NSMutableDictionary *attrs = [[NSMutableDictionary alloc] initWithObjectsAndKeys:owner,@"PomletOwner",nil];
            retained = [[NSTextStorage alloc] initWithString:@"owned" attributes:attrs];
            [attrs removeAllObjects]; [attrs release]; [owner release];
        }
        check(destroyed == 0, @"storage attributes retain owner after original dictionary ends");
        [retained release];
        check(destroyed == 1, @"storage deallocation releases attribute owner");
        fprintf(stderr, "TEXT STORAGE INITIALIZERS PASS\n");
    }
    return 0;
}
