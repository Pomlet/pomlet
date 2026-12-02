#import <Foundation/Foundation.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <unistd.h>

@interface NSObject (OfficeSilentRefresh)
- (id)initWithViewController:(id)controller;
- (void)refreshLicenseStatusWithCompletion:(void (^)(BOOL))completion;
@end

static _Atomic(BOOL) completed, result;

int main(void) {
    struct rlimit noCore = {0, 0};
    setrlimit(RLIMIT_CORE, &noCore);
    alarm(45);
    setvbuf(stdout, NULL, _IOLBF, 0);

    @autoreleasepool {
        // This standalone probe has no application identity. Never run it in
        // the real prefix or substitute an identity/credential-store provider.
        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            ![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/db/pomlet-owned-cache-marker"])
            return 2;

        puts("SILENT REFRESH phase=isolated");
        if (![[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso99.framework"] load])
            return 2;
        Class sourceClass = NSClassFromString(@"CPCActivationDataSourceImpl");
        if (!sourceClass || ![sourceClass instancesRespondToSelector:@selector(initWithViewController:)] ||
            ![sourceClass instancesRespondToSelector:@selector(refreshLicenseStatusWithCompletion:)])
            return 2;

        puts("SILENT REFRESH phase=loaded");
        id source = [[sourceClass alloc] initWithViewController:nil];
        if (!source) return 2;
        [source refreshLicenseStatusWithCompletion:^(BOOL licensed) {
            atomic_store(&result, licensed);
            atomic_store(&completed, YES);
        }];

        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:15];
        while (!atomic_load(&completed) && [deadline timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];

        BOOL finished = atomic_load(&completed);
        BOOL licensed = atomic_load(&result);
        printf("SILENT REFRESH completed=%d licensed=%d\n", finished, licensed);
        // On timeout, keep the datasource alive until process teardown: the
        // installed action exposes no cancellation contract.
        if (finished) [source release];
        return finished && !licensed ? 0 : 1;
    }
}
