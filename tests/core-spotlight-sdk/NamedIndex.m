#import <Foundation/Foundation.h>
#ifdef ORIEL_OWNED_PROVIDER
#import "../../src/frameworks/CoreSpotlightRuntime/src/CoreSpotlightRuntime.m"
#else
#import <CoreSpotlight/CoreSpotlight.h>
#endif
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>

static unsigned delegateReleases;
@interface IndexDelegateProbe : NSObject @end
@implementation IndexDelegateProbe
- (void)dealloc {
    delegateReleases++;
    [super dealloc];
}
@end

int main(void) {
    @autoreleasepool {
        NSMutableString *name = [[NSMutableString alloc] initWithString:@"oriel-offscreen-index"];
        CSSearchableIndex *named = [[CSSearchableIndex alloc] initWithName:name];
        assert(named != nil);
        CSSearchableIndex *protected = [[CSSearchableIndex alloc] initWithName:name protectionClass:@"NSFileProtectionComplete"];
        assert(protected != nil && protected != named);
        [name appendString:@"-mutated"];
        [name release];
        @autoreleasepool {
            assert([CSSearchableIndex defaultSearchableIndex] == [CSSearchableIndex defaultSearchableIndex]);
        }
        assert([CSSearchableIndex defaultSearchableIndex] != named);
#ifdef ORIEL_DARLING
        assert(![CSSearchableIndex isIndexingAvailable]);
#endif
#ifdef ORIEL_OWNED_PROVIDER
        @autoreleasepool {
            assert([OrielIndexState(named)->name isEqualToString:@"oriel-offscreen-index"]);
            assert([OrielIndexState(protected)->protectionClass isEqualToString:@"NSFileProtectionComplete"]);
        }
#endif
        IndexDelegateProbe *delegate = [[IndexDelegateProbe alloc] init];
        named.indexDelegate = (id<CSSearchableIndexDelegate>)delegate;
        @autoreleasepool {
            assert(named.indexDelegate == (id)delegate);
        }
        [delegate release];
        assert(delegateReleases == 1 && named.indexDelegate == nil);

        IndexDelegateProbe *survivor = [[IndexDelegateProbe alloc] init];
        @autoreleasepool {
            protected.indexDelegate = (id<CSSearchableIndexDelegate>)survivor;
        }
#ifdef ORIEL_OWNED_PROVIDER
        id weakState = nil;
        @autoreleasepool {
            objc_storeWeak(&weakState, OrielIndexState(protected));
        }
#endif
        [protected release];
        assert(delegateReleases == 1);
#ifdef ORIEL_OWNED_PROVIDER
        assert(objc_loadWeak(&weakState) == nil);
        objc_storeWeak(&weakState, nil);
#endif
        [survivor release];
        assert(delegateReleases == 2);
        [named release];
        puts("CORE SPOTLIGHT NAMED INDEX CONSTRUCTION WEAK DELEGATE POOLS PASS");
    }
    return 0;
}
