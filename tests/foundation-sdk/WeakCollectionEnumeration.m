#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message);
        exit(1);
    }
}

static void checkCollection(id collection, BOOL map, BOOL weak, NSUInteger liveCount) {
    NSMutableArray *live = [NSMutableArray array];
    NSAutoreleasePool *insertionPool = [NSAutoreleasePool new];

    for (NSUInteger index = 0; index < liveCount + 40; index++) {
        NSObject *object = [NSObject new];
        if (index < liveCount) [live addObject:object];
        if (map) [collection setObject:@YES forKey:object];
        else [collection addObject:object];
        [object release];
    }

    [insertionPool drain];
    NSUInteger expected = weak ? liveCount : liveCount + 40;
    NSFastEnumerationState state = {0};
    id buffer[7];
    NSMutableSet *seen = [NSMutableSet set];

    for (NSUInteger batch = 0; ; batch++) {
        require(batch < 100, "enumeration terminates");
        for (NSUInteger index = 0; index < 7; index++) buffer[index] = [NSNull null];
        NSUInteger count = [collection countByEnumeratingWithState:&state objects:buffer count:7];
        require(count <= 7, "batch respects capacity");
        if (!count) break;

        for (NSUInteger index = 0; index < count; index++) {
            id object = state.itemsPtr[index];
            require(object != nil && object != [NSNull null], "every reported slot is filled");
            if (weak) require([live indexOfObjectIdenticalTo:object] != NSNotFound, "only live objects are returned");
            require(![seen containsObject:object], "objects are returned once");
            [seen addObject:object];
        }
    }

    require([seen count] == expected, "all live entries are enumerated");
    NSUInteger fastCount = 0;
    for (id object in collection) {
        require([seen containsObject:object], "language enumeration returns the same objects");
        fastCount++;
    }
    require(fastCount == expected, "language enumeration has the expected count");
}

int main(void) {
    @autoreleasepool {
        for (NSUInteger liveCount = 0; liveCount <= 50; liveCount += 25) {
            checkCollection([NSHashTable weakObjectsHashTable], NO, YES, liveCount);
            checkCollection([NSMapTable weakToStrongObjectsMapTable], YES, YES, liveCount);
        }
        checkCollection([NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory], NO, NO, 50);
        checkCollection([NSMapTable strongToStrongObjectsMapTable], YES, NO, 50);
        puts("PASS: weak and strong collection enumeration");
    }
    return 0;
}
