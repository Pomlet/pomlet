#import <Foundation/Foundation.h>
#include <assert.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>

@interface NSNumber (ReverseComparison)
- (NSComparisonResult)_reverseCompare:(NSNumber *)other;
@end

@interface Flag : NSObject
@property(getter=isHidden) BOOL hidden;
@end
@implementation Flag
@end

static NSComparisonResult reversed(NSComparisonResult value) {
    if (value == NSOrderedSame)
        return NSOrderedSame;
    return value == NSOrderedAscending ? NSOrderedDescending : NSOrderedAscending;
}

int main(void) {
    @autoreleasepool {
        NSArray *numbers = @[@(-1), @0, @1, @2, @(-0.0), @0.5,
                @(-INFINITY), @(INFINITY), @(NAN), @(LLONG_MIN), @(LLONG_MAX)];
        const NSComparisonResult expectedResults[2][11] = {
            {NSOrderedAscending, NSOrderedSame, NSOrderedDescending, NSOrderedDescending,
             NSOrderedSame, NSOrderedDescending, NSOrderedAscending, NSOrderedDescending,
             NSOrderedAscending, NSOrderedAscending, NSOrderedDescending},
            {NSOrderedAscending, NSOrderedAscending, NSOrderedSame, NSOrderedDescending,
             NSOrderedAscending, NSOrderedAscending, NSOrderedAscending, NSOrderedDescending,
             NSOrderedAscending, NSOrderedAscending, NSOrderedDescending}
        };
        unsigned cases = 0;
        for (NSNumber *boolean in @[@NO, @YES]) {
            NSNumber *integer = boolean.boolValue ? @1 : @0;
            unsigned index = 0;
            for (NSNumber *number in numbers) {
                NSComparisonResult expected = expectedResults[boolean.boolValue][index++];
                assert([number compare:integer] == expected);
                NSComparisonResult actual = [number compare:boolean];
                NSComparisonResult reverse = [boolean compare:number];
                fprintf(stderr, "NUMBER case=%u boolean=%d expected=%ld actual=%ld reverse=%ld\n",
                        cases++, boolean.boolValue, (long)expected, (long)actual, (long)reverse);
                assert(actual == expected && reverse == reversed(expected));
                assert([number isEqual:boolean] == (expected == NSOrderedSame));
                assert([boolean isEqual:number] == (expected == NSOrderedSame));
                assert([number isEqualToNumber:boolean] == (expected == NSOrderedSame));
                assert([boolean isEqualToNumber:number] == (expected == NSOrderedSame));
                if ([number respondsToSelector:@selector(_reverseCompare:)])
                    assert([number _reverseCompare:boolean] == reversed(expected));
            }
        }
        Flag *visible = [Flag new];
        Flag *hidden = [Flag new];
        hidden.hidden = YES;
        NSArray *flags = @[visible, hidden];
        for (NSString *format in @[@"isHidden == NO", @"hidden == NO", @"isHidden == FALSE", @"isHidden == 0"]) {
            NSPredicate *predicate = [NSPredicate predicateWithFormat:format];
            NSArray *result = [flags filteredArrayUsingPredicate:predicate];
            fprintf(stderr, "FILTER %s count=%lu\n", format.UTF8String, (unsigned long)result.count);
            assert(result.count == 1 && result[0] == visible);
        }
        for (NSString *format in @[@"isHidden == YES", @"isHidden != NO", @"isHidden > FALSE"]) {
            NSPredicate *predicate = [NSPredicate predicateWithFormat:format];
            NSArray *result = [flags filteredArrayUsingPredicate:predicate];
            assert(result.count == 1 && result[0] == hidden);
        }
        [hidden release];
        [visible release];
    }
    puts("PASS number/boolean equality, ordering and hidden-key predicates");
}
