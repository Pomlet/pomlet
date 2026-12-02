#ifdef POMLET_OWNED_PROVIDER
#define NSNotificationCenter PomletOwnedNotificationCenter
#define NSNotification PomletOwnedNotification
#endif
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <stdatomic.h>
#include <string.h>
#ifdef POMLET_DARLING
#include <dlfcn.h>
#endif

static _Atomic unsigned destroyed;
static _Atomic unsigned delivered;
@interface SelectorObserver : NSObject
@end
@implementation SelectorObserver
- (void)receive:(NSNotification *)note { atomic_fetch_add(&delivered, 1); }
- (void)dealloc { atomic_fetch_add(&destroyed, 1); [super dealloc]; }
@end

@interface ReentrantObserver : NSObject {
    NSNotificationCenter *_center;
    unsigned _calls;
}
@property(readonly) unsigned calls;
- (instancetype)initWithCenter:(NSNotificationCenter *)center;
@end
@implementation ReentrantObserver
@synthesize calls = _calls;
- (instancetype)initWithCenter:(NSNotificationCenter *)center {
    if ((self = [super init])) { _center = [center retain]; }
    return self;
}
- (void)receive:(NSNotification *)note {
    _calls++;
    [_center removeObserver:self];
    [_center postNotificationName:note.name object:note.object];
}
- (void)dealloc { [_center release]; [super dealloc]; }
@end

#ifdef POMLET_OWNED_PROVIDER
static unsigned teardownRemovals;
@interface TeardownObserver : SelectorObserver {
    NSNotificationCenter *_center;
}
- (instancetype)initWithCenter:(NSNotificationCenter *)center;
@end
@implementation TeardownObserver
- (instancetype)initWithCenter:(NSNotificationCenter *)center {
    if ((self = [super init])) _center = [center retain];
    return self;
}
- (void)dealloc {
    [_center removeObserver:self];
    teardownRemovals++;
    [_center release];
    [super dealloc];
}
@end

static NSUInteger entryCount(NSNotificationCenter *center) {
    Ivar ivar = class_getInstanceVariable([center class], "_observers");
    assert(ivar != NULL);
    return [object_getIvar(center, ivar) count];
}
#endif

static dispatch_semaphore_t callbackStarted;
static dispatch_semaphore_t callbackFinish;
@interface InflightObserver : SelectorObserver @end
@implementation InflightObserver
- (void)receive:(NSNotification *)note {
    [super receive:note];
    dispatch_semaphore_signal(callbackStarted);
    assert(dispatch_semaphore_wait(callbackFinish, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
}
@end

static _Atomic unsigned captureDestroyed;
@interface BlockCapture : NSObject
- (void)touch;
@end
@implementation BlockCapture
- (void)touch { atomic_fetch_add(&delivered, 1); }
- (void)dealloc { atomic_fetch_add(&captureDestroyed, 1); [super dealloc]; }
@end

@interface WeakDenyingObserver : SelectorObserver @end
@implementation WeakDenyingObserver
- (id)retain { return [super retain]; }
- (oneway void)release { [super release]; }
- (BOOL)allowsWeakReference { return NO; }
- (BOOL)retainWeakReference { return NO; }
@end

static void waitForSemaphore(dispatch_semaphore_t semaphore) {
    assert(dispatch_semaphore_wait(semaphore, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSNotificationCenter *center = [[NSNotificationCenter alloc] init];
#ifdef POMLET_DARLING
        Method registration = class_getInstanceMethod([center class], @selector(addObserver:selector:name:object:));
        Dl_info image = {0};
        assert(registration != NULL && dladdr((const void *)method_getImplementation(registration), &image) != 0);
        printf("NOTIFICATION center implementation=%s\n", image.dli_fname);
#endif
#ifdef POMLET_OWNED_PROVIDER
        NSNotificationCenter *teardown = [[NSNotificationCenter alloc] init];
        @autoreleasepool {
            for (unsigned i = 0; i < 256; ++i) {
                TeardownObserver *item = [[TeardownObserver alloc] initWithCenter:teardown];
                [teardown addObserver:item selector:@selector(receive:) name:@"teardown" object:nil];
                [item release];
                // Explicit removal from dealloc must discard registration metadata,
                // rather than leave it until a future matching post prunes it.
                assert(entryCount(teardown) == 0);
            }
        }
        assert(teardownRemovals == 256);
        [teardown postNotificationName:@"teardown" object:nil];
        assert(atomic_load(&delivered) == 0);
        [teardown release];
        atomic_store(&destroyed, 0);
        puts("NOTIFICATION OWNED DEALLOC SELF REMOVAL BOUNDED METADATA PASS");
#endif
        NSObject *filter = [[NSObject alloc] init];
        SelectorObserver *observer = [[SelectorObserver alloc] init];
        [center addObserver:observer selector:@selector(receive:) name:@"lifetime" object:filter];
#ifdef POMLET_OWNED_PROVIDER
        id weakEntry = nil;
        @autoreleasepool {
            Ivar entriesIvar = class_getInstanceVariable([center class], "_observers");
            NSArray *entries = object_getIvar(center, entriesIvar);
            id entry = entries[0];
            Ivar observerIvar = class_getInstanceVariable([entry class], "_observer");
            Ivar selectorIvar = class_getInstanceVariable([entry class], "_selector");
            Ivar storageIvar = class_getInstanceVariable([entry class], "_storage");
            assert(ivar_getOffset(observerIvar) == 8 && ivar_getOffset(selectorIvar) == 16);
            assert(ivar_getOffset(storageIvar) == 56);
            NSUInteger storage;
            memcpy(&storage, (char *)entry + ivar_getOffset(storageIvar), sizeof(storage));
            assert(storage == 1);
            id *slot = (id *)((char *)entry + ivar_getOffset(observerIvar));
            assert(objc_loadWeak(slot) == observer);
            objc_storeWeak(&weakEntry, entry);
            puts("NOTIFICATION OWNED WEAK SLOT OFFSETS 8/16/56 STORAGE 1 PASS");
        }
#endif
        if (argc == 1 || strcmp(argv[1], "lifetime") != 0) {
            __block unsigned wildcardCalls = 0;
            id wildcard = [center addObserverForName:@"lifetime" object:nil queue:nil usingBlock:^(NSNotification *note) {
                wildcardCalls++;
            }];
            [center postNotificationName:@"lifetime" object:nil];
            assert(atomic_load(&delivered) == 0 && wildcardCalls == 1);
            [center removeObserver:wildcard];
            puts("NOTIFICATION NIL POST OBJECT FILTER PASS");
        }
        [center postNotificationName:@"other" object:filter];
        [center postNotificationName:@"lifetime" object:[[NSObject new] autorelease]];
        assert(atomic_load(&delivered) == 0);
        [center postNotificationName:@"lifetime" object:filter];
        assert(atomic_load(&delivered) == 1);
        @autoreleasepool { [observer release]; }
        assert(atomic_load(&destroyed) == 1);
        fputs("NOTIFICATION observer deallocated; posting again\n", stderr);
        @autoreleasepool { [center postNotificationName:@"lifetime" object:filter]; }
        assert(atomic_load(&delivered) == 1);
#ifdef POMLET_OWNED_PROVIDER
        assert(objc_loadWeak(&weakEntry) == nil);
        objc_storeWeak(&weakEntry, nil);
        Ivar entriesIvar = class_getInstanceVariable([center class], "_observers");
        assert([object_getIvar(center, entriesIvar) count] == 0);
        puts("NOTIFICATION OWNED DEAD ENTRY PRUNING DESTRUCTION PASS");
#endif
        puts("NOTIFICATION ORDINARY LIFETIME FILTER POOLS PASS");

        ReentrantObserver *reentrant = [[ReentrantObserver alloc] initWithCenter:center];
        [center addObserver:reentrant selector:@selector(receive:) name:@"reentrant" object:nil];
        [center postNotificationName:@"reentrant" object:nil];
        [center postNotificationName:@"reentrant" object:nil];
        assert(reentrant.calls == 1);
        [reentrant release];
        puts("NOTIFICATION SELF REMOVAL REENTRANT PASS");

        SelectorObserver *removed = [[SelectorObserver alloc] init];
        [center addObserver:removed selector:@selector(receive:) name:@"removed-first" object:filter];
        [center addObserver:removed selector:@selector(receive:) name:@"removed-second" object:nil];
        [center removeObserver:removed name:@"removed-first" object:filter];
        [center postNotificationName:@"removed-first" object:filter];
        [center removeObserver:removed name:nil object:nil];
        [center postNotificationName:@"removed-second" object:nil];
        assert(atomic_load(&delivered) == 1);
        [removed release];
        assert(atomic_load(&destroyed) == 2);
        puts("NOTIFICATION FILTERED NIL NAME REMOVAL PASS");

        callbackStarted = dispatch_semaphore_create(0);
        callbackFinish = dispatch_semaphore_create(0);
        dispatch_semaphore_t postingFinished = dispatch_semaphore_create(0);
        InflightObserver *inflight = [[InflightObserver alloc] init];
        [center addObserver:inflight selector:@selector(receive:) name:@"inflight" object:nil];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            @autoreleasepool { [center postNotificationName:@"inflight" object:nil]; }
            dispatch_semaphore_signal(postingFinished);
        });
        waitForSemaphore(callbackStarted);
        [center removeObserver:inflight];
        [inflight release];
        assert(atomic_load(&destroyed) == 2);
        dispatch_semaphore_signal(callbackFinish);
        waitForSemaphore(postingFinished);
        assert(atomic_load(&destroyed) == 3);
        [center postNotificationName:@"inflight" object:nil];
        dispatch_release(postingFinished);
        dispatch_release(callbackFinish);
        dispatch_release(callbackStarted);
        puts("NOTIFICATION INFLIGHT PROMOTED LIFETIME PASS");

        @autoreleasepool {
            BlockCapture *capture = [[BlockCapture alloc] init];
            id token = [[center addObserverForName:@"block" object:nil queue:nil usingBlock:^(NSNotification *note) {
                [capture touch];
            }] retain];
            [capture release];
            [token release];
            assert(atomic_load(&captureDestroyed) == 0);
            [center postNotificationName:@"block" object:nil];
            assert(atomic_load(&delivered) == 3);
            [center removeObserver:token];
        }
        assert(atomic_load(&captureDestroyed) == 1);
        [center postNotificationName:@"block" object:nil];
        assert(atomic_load(&delivered) == 3);
        puts("NOTIFICATION BLOCK TOKEN CAPTURE PASS");

        WeakDenyingObserver *denied = [[WeakDenyingObserver alloc] init];
        [center addObserver:denied selector:@selector(receive:) name:@"denied" object:nil];
        [center postNotificationName:@"denied" object:nil];
        assert(atomic_load(&delivered) == 4);
        [center removeObserver:denied];
        [denied release];
        [center postNotificationName:@"denied" object:nil];
        assert(atomic_load(&delivered) == 4);
        puts("NOTIFICATION LIVE WEAK DENIAL REMOVAL PASS");
        [filter release];
        [center release];
    }
    puts("NOTIFICATION SUPPORTED WEAK PASS");
    return 0;
}
