#import <CoreSpotlight/CoreSpotlight.h>
#import <objc/runtime.h>

NSString *const CSIndexErrorDomain = @"CSIndexErrorDomain";

@interface OrielCSSearchableIndexState : NSObject {
@public
    NSString *name;
    NSString *protectionClass;
    id delegate;
}
- (instancetype)initWithName:(NSString *)indexName protectionClass:(NSString *)indexProtectionClass;
@end

@implementation OrielCSSearchableIndexState
- (instancetype)initWithName:(NSString *)indexName protectionClass:(NSString *)indexProtectionClass {
    if ((self = [super init])) {
        name = [indexName copy];
        protectionClass = [indexProtectionClass copy];
        objc_storeWeak(&delegate, nil);
    }
    return self;
}

- (void)dealloc {
    objc_storeWeak(&delegate, nil);
    [name release];
    [protectionClass release];
    [super dealloc];
}
@end

static unsigned char OrielIndexStateKey;

static OrielCSSearchableIndexState *OrielIndexState(CSSearchableIndex *index) {
    return objc_getAssociatedObject(index, &OrielIndexStateKey);
}

static OrielCSSearchableIndexState *OrielEnsureIndexState(CSSearchableIndex *index) {
    @synchronized (index) {
        OrielCSSearchableIndexState *state = OrielIndexState(index);
        if (state == nil) {
            state = [[[OrielCSSearchableIndexState alloc] initWithName:nil protectionClass:nil] autorelease];
            objc_setAssociatedObject(index, &OrielIndexStateKey, state, OBJC_ASSOCIATION_RETAIN);
        }
        return state;
    }
}

@implementation CSSearchableIndex (OrielNamedIndex)
+ (BOOL)isIndexingAvailable {
    // This provider has no Spotlight indexing backend.
    return NO;
}

+ (instancetype)defaultSearchableIndex {
    static CSSearchableIndex *index;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        index = [[CSSearchableIndex alloc] initWithName:@"default"];
    });
    return index;
}

- (instancetype)initWithName:(NSString *)name {
    return [self initWithName:name protectionClass:nil];
}

- (instancetype)initWithName:(NSString *)name protectionClass:(NSFileProtectionType)protectionClass {
    if ((self = [super init])) {
        OrielCSSearchableIndexState *state = [[OrielCSSearchableIndexState alloc] initWithName:name protectionClass:protectionClass];
        if (state == nil) {
            [self release];
            return nil;
        }

        objc_setAssociatedObject(self, &OrielIndexStateKey, state, OBJC_ASSOCIATION_RETAIN);
        [state release];
    }
    return self;
}

- (void)indexSearchableItems:(NSArray<CSSearchableItem *> *)items completionHandler:(void (^)(NSError *))completionHandler {
    if (completionHandler == nil) {
        return;
    }

    // Queueing copies the callback and its captures. The unavailable backend
    // neither reads the supplied items nor retains the index for this response.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        @autoreleasepool {
            NSError *error = [NSError errorWithDomain:CSIndexErrorDomain
                                                code:CSIndexErrorCodeIndexingUnsupported
                                            userInfo:nil];
            completionHandler(error);
        }
    });
}

- (id<CSSearchableIndexDelegate>)indexDelegate {
    OrielCSSearchableIndexState *state = OrielIndexState(self);
    return state == nil ? nil : objc_loadWeak(&state->delegate);
}

- (void)setIndexDelegate:(id<CSSearchableIndexDelegate>)delegate {
    OrielCSSearchableIndexState *state = OrielEnsureIndexState(self);
    if (state != nil) {
        objc_storeWeak(&state->delegate, delegate);
    }
}
@end
