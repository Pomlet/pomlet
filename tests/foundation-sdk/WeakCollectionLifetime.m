#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static NSUInteger destroyed;
static NSUInteger copies;

@interface CollectionItem : NSObject <NSCopying>
@end

@implementation CollectionItem
- (id)copyWithZone:(NSZone *)zone {
    copies++;
    return [[[self class] allocWithZone:zone] init];
}

- (void)dealloc {
    destroyed++;
    [super dealloc];
}
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s (destroyed=%lu)\n", message, (unsigned long)destroyed);
        exit(1);
    }
}

static void weakTeardown(void) {
    for (NSUInteger pass = 0; pass < 16; pass++) {
        NSAutoreleasePool *pool = [NSAutoreleasePool new];
        NSMutableArray *owners = [NSMutableArray new];
        NSHashTable *hash = [[NSHashTable weakObjectsHashTable] retain];
        NSMapTable *map = [[NSMapTable weakToWeakObjectsMapTable] retain];

        for (NSUInteger index = 0; index < 128; index++) {
            CollectionItem *item = [CollectionItem new];
            [owners addObject:item];
            [hash addObject:item];
            [map setObject:item forKey:item];
            [item release];
        }

        NSHashTable *copy = [hash copy];
        [hash removeAllObjects];
        [hash release];
        [copy release];
        [map removeAllObjects];
        [map release];
        [pool drain];

        // Reuse collection storage before the surviving objects deallocate.
        pool = [NSAutoreleasePool new];
        for (NSUInteger index = 0; index < 256; index++) {
            NSMutableData *reuse = [NSMutableData dataWithLength:1024];
            memset([reuse mutableBytes], 0x4b, 1024);
        }
        [owners release];
        [pool drain];
        require(destroyed == (pass + 1) * 128, "weak collections do not retain their objects");
    }
}

static void strongOwnership(void) {
    NSUInteger before = destroyed;
    NSHashTable *hash = [[NSHashTable alloc] initWithOptions:NSPointerFunctionsStrongMemory capacity:0];
    CollectionItem *item = [CollectionItem new];
    [hash addObject:item];
    [item release];
    require(destroyed == before, "strong hash owns its object");
    NSHashTable *copy = [hash copy];
    [hash release];
    require(destroyed == before, "copied strong hash owns its object");
    [copy release];
    require(destroyed == before + 1, "strong hashes release their object exactly once");

    NSMapTable *map = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory
        valueOptions:NSPointerFunctionsStrongMemory capacity:0];
    item = [CollectionItem new];
    [map setObject:item forKey:item];
    [item release];
    require(destroyed == before + 1, "strong map owns its key and value");
    [map release];
    require(destroyed == before + 2, "strong map releases both key and value ownership");

    hash = [[NSHashTable alloc] initWithOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsCopyIn
        capacity:0];
    item = [CollectionItem new];
    [hash addObject:item];
    require(copies == 1, "copy-in invokes the copy callback once");
    [item release];
    require(destroyed == before + 3, "copy-in does not retain the original object");
    [hash release];
    require(destroyed == before + 4, "copy-in releases its copied object");
}

int main(void) {
    @autoreleasepool {
        weakTeardown();
        strongOwnership();
        puts("PASS: weak storage teardown and strong collection ownership");
    }
    return 0;
}
