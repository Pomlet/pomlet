// SDK-built client of Darling's unsupported-registration boundary.
// Do not run against native ServiceManagement: registration has real effects.
#import <Foundation/Foundation.h>
#import <ServiceManagement/ServiceManagement.h>
#import <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message);
        exit(1);
    }
}

static void checkMissing(SMAppService *service, NSInteger registrationCode) {
    require(service != nil, "factory returns a service identity");
    require(service.status == SMAppServiceStatusNotFound, "absent helper is not found");

    NSError *error = nil;
    require(![service registerAndReturnError:&error], "absent helper cannot register");
    require([error.domain isEqualToString:SMAppServiceErrorDomain], "registration error domain");
    require(error.code == registrationCode, "registration error identifies missing helper");
    require(![service registerAndReturnError:NULL], "registration permits null error output");
    require(service.status == SMAppServiceStatusNotFound, "failed registration preserves absent status");

    error = nil;
    require(![service unregisterAndReturnError:&error], "unregistered helper cannot unregister");
    require(error.code == kSMErrorJobNotFound, "unregistration reports missing job");
    require(![service unregisterAndReturnError:NULL], "unregistration permits null error output");
}

int main(void) {
    @autoreleasepool {
        SMAppService *main = [SMAppService mainAppService];
        require(main == [SMAppService mainAppService], "main app identity is stable");
        require(main.status == SMAppServiceStatusNotRegistered, "main app starts unregistered");

        NSError *error = nil;
        require(![main registerAndReturnError:&error], "unsupported backend never claims registration");
        require([error.domain isEqualToString:SMAppServiceErrorDomain], "backend error domain");
        require(error.code == kSMErrorServiceUnavailable, "unsupported backend is unavailable");
        require(main.status == SMAppServiceStatusNotRegistered, "registration failure preserves status");

        checkMissing([SMAppService loginItemServiceWithIdentifier:@"invalid.pomlet.missing.helper.800"], kSMErrorToolNotValid);
        checkMissing([SMAppService agentServiceWithPlistName:@"invalid.pomlet.missing.agent.800.plist"], kSMErrorJobPlistNotFound);
        checkMissing([SMAppService daemonServiceWithPlistName:@"invalid.pomlet.missing.daemon.800.plist"], kSMErrorJobPlistNotFound);
        checkMissing([SMAppService agentServiceWithPlistName:@"../Info.plist"], kSMErrorJobPlistNotFound);
        require([SMAppService statusForLegacyURL:[NSURL URLWithString:@"https://example.invalid/job.plist"]] == SMAppServiceStatusNotFound, "nonfile legacy URL is absent");
        require([SMAppService statusForLegacyURL:[NSURL fileURLWithPath:@"/Library/LaunchAgents/invalid.pomlet.missing.800.plist"]] == SMAppServiceStatusNotFound, "missing legacy plist is absent");

        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block NSUInteger calls = 0;
        __block BOOL completionError = NO;
        [main unregisterWithCompletionHandler:^(NSError *failure) {
            calls++;
            completionError = [failure.domain isEqualToString:SMAppServiceErrorDomain]
                && failure.code == kSMErrorJobNotFound;
            dispatch_semaphore_signal(done);
        }];
        require(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0, "completion is delivered");
        require(completionError, "completion reports actual unregistration failure");
        require(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 10)) != 0, "completion is not repeated");
        require(calls == 1, "completion runs exactly once");
        dispatch_release(done);

        puts("PASS: SMAppService truthful unsupported-registration boundary");
    }

    return 0;
}
