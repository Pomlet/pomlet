// CFLAGS: -framework Foundation -framework CoreSpotlight
// Copyright (C) 2026 Darling developers
//
// Named and default CSSearchableIndex construction, and the zeroing weak indexDelegate. Asserts.
#import <Foundation/Foundation.h>
#import <CoreSpotlight/CoreSpotlight.h>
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
        NSMutableString *name = [[NSMutableString alloc] initWithString:@"pomlet-offscreen-index"];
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
        assert(![CSSearchableIndex isIndexingAvailable]);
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
        [protected release];
        assert(delegateReleases == 1);
        [survivor release];
        assert(delegateReleases == 2);
        [named release];
        puts("CORE SPOTLIGHT NAMED INDEX CONSTRUCTION WEAK DELEGATE POOLS PASS");
    }
    return 0;
}
