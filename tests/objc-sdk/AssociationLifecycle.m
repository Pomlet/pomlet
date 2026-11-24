#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

static NSUInteger destroyed;
static char associationKey;

// This spelling deliberately exercises the removed class-specific workaround.
@interface SKVObserverRegistry : NSObject
@end

@implementation SKVObserverRegistry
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

static void attach(NSObject *owner) {
    SKVObserverRegistry *registry = [[SKVObserverRegistry alloc] init];
    objc_setAssociatedObject(owner, &associationKey, registry, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [registry release];
    require(objc_getAssociatedObject(owner, &associationKey) != nil, "association retains the registry");
}

int main(void) {
    @autoreleasepool {
        NSObject *owner = [[NSObject alloc] init];
        attach(owner);
        require(destroyed == 0, "association owns registry before removal");
        objc_removeAssociatedObjects(owner);
        require(destroyed == 1, "explicit removal releases registry exactly once");
        require(objc_getAssociatedObject(owner, &associationKey) == nil, "explicit removal clears association");
        objc_removeAssociatedObjects(owner);
        require(destroyed == 1, "repeated removal does not release twice");
        [owner release];
        require(destroyed == 1, "owner deallocation after removal does not release twice");

        owner = [[NSObject alloc] init];
        attach(owner);
        [owner release];
        require(destroyed == 2, "owner deallocation releases retained registry");

        owner = [[NSObject alloc] init];
        attach(owner);
        attach(owner);
        require(destroyed == 3, "replacing association releases previous registry");
        objc_setAssociatedObject(owner, &associationKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        require(destroyed == 4, "clearing association releases replacement registry");
        objc_removeAssociatedObjects(owner);
        [owner release];
        require(destroyed == 4, "cleanup after clearing does not release twice");

        puts("PASS: retained SKVObserverRegistry associations release exactly once");
    }

    return 0;
}
