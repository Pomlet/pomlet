#import <Foundation/Foundation.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

@interface NSObject (OwnedDataProtectionAvailability)
+ (void)sharedStartup;
- (id)readAllAccounts:(NSString *)correlation telemetry:(id)telemetry;
- (id)getError;
- (long long)getErrorCode;
@end

int main(int argc, char **argv) {
    struct rlimit noCore = {0, 0};
    setrlimit(RLIMIT_CORE, &noCore);
    alarm(30);
    setvbuf(stdout, NULL, _IOLBF, 0);
    BOOL unavailable = argc == 2 && !strcmp(argv[1], "--unavailable");
    if (argc != 1 && !unavailable) return 2;

    @autoreleasepool {
        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
        if (![[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"] load])
            return 2;
        [NSClassFromString(@"MSALInternal") sharedStartup];
        id storage = [[NSClassFromString(@"MSAIStorageManagerImpl") alloc] init];
        if (!storage) return 2;

        // The normal backend selection is unmodified. This unsigned executable
        // must be denied by an available service, not assigned an access group.
        id response = [storage readAllAccounts:[[NSUUID UUID] UUIDString] telemetry:nil];
        id error = [response getError];
        long long code = [error getErrorCode];
        long long expected = unavailable ? -25291 : -34018;
        BOOL passed = response && error && code == expected;
        printf("OFFICE DATA PROTECTION response=%d error=%d code=%lld expected=%lld passed=%d\n",
            response != nil, error != nil, code, expected, passed);
        [storage release];
        return passed ? 0 : 1;
    }
}
