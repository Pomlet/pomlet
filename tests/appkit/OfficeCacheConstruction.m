#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSObject (OwnedCacheConstruction)
- (id)initWithGroup:(NSString *)group trustedApplications:(NSArray *)applications error:(NSError **)error;
@end

int main(void)
{
    @autoreleasepool {
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        if (![office load]) return 2;

        Class wrapper = NSClassFromString(@"MSAIMacKeychainTokenCache");
        if (!wrapper) return 2;
        NSError *missingGroupError = nil;
        id missingGroupCache = [[wrapper alloc] initWithGroup:nil
            trustedApplications:nil error:&missingGroupError];
        BOOL rejectedMissingGroup = missingGroupCache == nil && missingGroupError != nil;
        [missingGroupCache release];
        printf("OFFICE CACHE CONSTRUCTION nilGroupRejected=%d\n", rejectedMissingGroup);

        BOOL passed = rejectedMissingGroup;
        // Construction creates access descriptors and query dictionaries only.
        // Never call cache operations: they may synchronize an entire stored
        // credential bucket even when given an owned synthetic item key.
        for (NSString *name in @[@"MSAIMacKeychainTokenCache", @"MSAIMSIDMacKeychainTokenCache"]) {
            Class type = NSClassFromString(name);
            if (!type) return 2;
            NSError *error = nil;
            id cache = nil;
            BOOL exception = NO;
            @try {
                cache = [[type alloc] initWithGroup:@"pomlet.owned.fixture"
                    trustedApplications:nil error:&error];
            } @catch (NSException *caught) {
                exception = YES;
            }
            printf("OFFICE CACHE CONSTRUCTION class=%s initialized=%d errorCode=%ld exception=%d\n",
                [name UTF8String], cache != nil, (long)error.code, exception);
            passed &= cache != nil && error == nil && !exception;
            [cache release];
        }
        return passed ? 0 : 1;
    }
}
