#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "ARRAY RANGE FAIL %s\n", message);
        exit(31);
    }
}

static void removeRange(NSMutableArray *array, NSRange range) {
    @try {
        [array removeObjectsInRange:range];
    } @catch (NSException *exception) {
        check(NO, "valid removal must not throw or wrap below index zero");
    }
}

int main(void) {
    @autoreleasepool {
        NSMutableArray *array = [NSMutableArray array];
        removeRange(array, NSMakeRange(0, 0));
        check(array.count == 0, "empty range on empty array");

        [array addObjectsFromArray:@[@0, @1, @2, @3]];
        removeRange(array, NSMakeRange(0, 2));
        check([array isEqualToArray:@[@2, @3]], "prefix removal preserves the suffix");

        removeRange(array, NSMakeRange(2, 0));
        check([array isEqualToArray:@[@2, @3]], "empty range at the end");

        [array setArray:@[@0, @1, @2, @3]];
        removeRange(array, NSMakeRange(1, 2));
        check([array isEqualToArray:@[@0, @3]], "middle removal preserves both ends");

        NSRange invalid[] = {NSMakeRange(3, 0), NSMakeRange(1, 2),
                             NSMakeRange(1, NSUIntegerMax)};
        for (NSUInteger i = 0; i < sizeof(invalid) / sizeof(invalid[0]); i++) {
            BOOL raised = NO;
            @try {
                [array removeObjectsInRange:invalid[i]];
            } @catch (NSException *exception) {
                raised = [exception.name isEqualToString:NSRangeException];
            }
            check(raised, "invalid and overflowing ranges raise NSRangeException");
            check([array isEqualToArray:@[@0, @3]], "invalid removal leaves the array intact");
        }

        removeRange(array, NSMakeRange(0, array.count));
        check(array.count == 0, "full removal stops at zero");
        puts("ARRAY RANGE PASS empty, prefix, middle, full and invalid removals");
    }
    return 0;
}
