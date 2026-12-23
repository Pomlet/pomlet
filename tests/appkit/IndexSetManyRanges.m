// An index set made of many separate ranges, as a set of sparse byte values is: -count, -indexGreaterThanIndex:,
// -indexLessThanIndex: and -getIndexes:maxCount:inIndexRange: must agree on the members, and a buffer sized by
// -count must hold every index the set hands out. Sets with more than 32 ranges used to smash the stack in -count.
#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

enum { Sentinel = 0x5a5a5a5a };

static void checkSet(NSIndexSet *set, NSUInteger expected, NSUInteger stride)
{
    assert([set count] == expected);
    assert([set firstIndex] == 0);
    assert([set lastIndex] == (expected - 1) * stride);

    NSUInteger visited = 0;
    for (NSUInteger index = [set firstIndex]; index != NSNotFound; index = [set indexGreaterThanIndex:index]) {
        assert(index == visited * stride);
        visited++;
    }
    assert(visited == expected);

    visited = 0;
    for (NSUInteger index = [set lastIndex]; index != NSNotFound; index = [set indexLessThanIndex:index])
        visited++;
    assert(visited == expected);

    assert([set indexGreaterThanOrEqualToIndex:1] == stride);
    assert([set indexLessThanOrEqualToIndex:stride + 1] == stride);
    assert([set containsIndex:stride] && ![set containsIndex:1]);

    // The buffer is exactly -count long and followed by guard words that must stay untouched.
    NSUInteger count = [set count];
    NSUInteger buffer[count + 4];
    for (NSUInteger i = 0; i < count + 4; i++)
        buffer[i] = Sentinel;
    assert([set getIndexes:buffer maxCount:count inIndexRange:NULL] == count);
    for (NSUInteger i = 0; i < count; i++)
        assert(buffer[i] == i * stride);
    for (NSUInteger i = count; i < count + 4; i++)
        assert(buffer[i] == Sentinel);

    __block NSUInteger enumerated = 0;
    [set enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        assert(index == enumerated * stride);
        enumerated++;
    }];
    assert(enumerated == expected);
}

int main(void)
{
    @autoreleasepool {
        NSUInteger sizes[] = {2, 31, 32, 33, 64, 128, 1000};
        for (size_t s = 0; s < sizeof sizes / sizeof sizes[0]; s++) {
            NSUInteger n = sizes[s];
            NSMutableIndexSet *set = [NSMutableIndexSet indexSet];
            for (NSUInteger i = 0; i < n; i++)
                [set addIndex:i * 2];
            checkSet(set, n, 2);

            // Repeated queries, and copies made the way a pending request is merged and handed to a worker.
            for (int repeat = 0; repeat < 100; repeat++)
                assert([set count] == n);
            NSMutableIndexSet *merged = [set mutableCopy];
            [merged addIndexes:set];
            checkSet(merged, n, 2);
            checkSet([[merged copy] autorelease], n, 2);

            // Removing an index and adding it back keeps the answers consistent.
            [merged removeIndex:2];
            assert([merged count] == n - 1 && [merged indexGreaterThanIndex:0] == (n > 2 ? 4 : NSNotFound));
            [merged addIndex:2];
            checkSet(merged, n, 2);
            [merged release];
        }
    }
    puts("PASS");
    return 0;
}
