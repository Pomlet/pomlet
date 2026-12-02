#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

static void check(BOOL value, NSString *reason) {
    if (!value) {
        fprintf(stderr, "ATTRIBUTES FAIL: %s\n", [reason UTF8String]);
        abort();
    }
}

@interface AttributeOwner : NSObject {
    int *_destroyed;
}
- (id)initWithCounter:(int *)counter;
@end
@implementation AttributeOwner
- (id)initWithCounter:(int *)counter { self = [super init]; _destroyed = counter; return self; }
- (void)dealloc { ++*_destroyed; [super dealloc]; }
@end

int main(void) {
    @autoreleasepool {
        NSMutableAttributedString *source = [[NSMutableAttributedString alloc] initWithString:@"abcdef" attributes:@{@"PomletKey":@"original"}];
        [source setAttributes:nil range:NSMakeRange(2, 2)];
        NSRange range;
        check([source attributesAtIndex:2 effectiveRange:&range].count == 0, @"nil clears selected attributes");
        check(NSEqualRanges(range, NSMakeRange(2, 2)), @"clear preserves run boundaries");
        check([[[source attributesAtIndex:1 effectiveRange:NULL] objectForKey:@"PomletKey"] isEqual:@"original"], @"preceding attributes remain");
        check([[[source attributesAtIndex:4 effectiveRange:NULL] objectForKey:@"PomletKey"] isEqual:@"original"], @"following attributes remain");
        [source setAttributes:nil range:NSMakeRange(0, 0)];
        check([[[source attributesAtIndex:0 effectiveRange:NULL] objectForKey:@"PomletKey"] isEqual:@"original"], @"zero length changes nothing");
        CFAttributedStringSetAttributes((CFMutableAttributedStringRef)source, CFRangeMake(0, 6), NULL, true);
        for (NSUInteger index = 0; index < source.length; ++index) {
            check([source attributesAtIndex:index effectiveRange:NULL].count == 0, @"public CF nil replacement clears attributes");
        }
        check([source.string isEqual:@"abcdef"], @"clearing attributes preserves characters");
        [source release];

        NSMutableAttributedString *empty = [[NSMutableAttributedString alloc] initWithString:@""];
        [empty setAttributes:nil range:NSMakeRange(0, 0)];
        CFAttributedStringSetAttributes((CFMutableAttributedStringRef)empty, CFRangeMake(0, 0), NULL, true);
        check(empty.length == 0, @"empty source accepts nil clear");
        [empty release];

        int destroyed = 0;
        NSMutableAttributedString *retained;
        @autoreleasepool {
            AttributeOwner *owner = [[AttributeOwner alloc] initWithCounter:&destroyed];
            retained = [[NSMutableAttributedString alloc] initWithString:@"owned" attributes:@{@"PomletOwner":owner}];
            [owner release];
        }
        check(destroyed == 0, @"attributed string retains its attribute owner");
        @autoreleasepool { [retained setAttributes:nil range:NSMakeRange(0, retained.length)]; }
        check(destroyed == 1, @"nil clear releases removed attribute owner");
        [retained release];
        check(destroyed == 1, @"removed owner is released exactly once");
        fprintf(stderr, "ATTRIBUTED NIL ATTRIBUTES PASS\n");
    }
    return 0;
}
