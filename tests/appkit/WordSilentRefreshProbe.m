#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

@interface NSObject (WordSilentRefreshProbe)
- (id)initWithViewController:(id)controller;
- (void)refreshLicenseStatusWithCompletion:(void (^)(BOOL))completion;
@end

// Diagnostic dylib, explicitly loaded for one private Word trial. It invokes
// the installed app's ordinary silent refresh, preserving all licence checks.
// The gate contains no data; no account, token, cache or error object is read.
static NSString *const gate = @"/private/var/pomlet-tests/compat1105/silent-refresh/go";

static void record(const char *name) {
    char path[256];
    snprintf(path, sizeof(path), "/private/var/pomlet-tests/compat1105/silent-refresh/%s", name);
    int descriptor = open(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
    if (descriptor >= 0) close(descriptor);
}

@interface PomletSilentRefreshProbe : NSObject
@end

@implementation PomletSilentRefreshProbe
+ (void)poll:(NSTimer *)timer {
    if (![[NSFileManager defaultManager] fileExistsAtPath:gate]) return;
    [timer invalidate];

    Class sourceClass = NSClassFromString(@"CPCActivationDataSourceImpl");
    if (!sourceClass || ![sourceClass instancesRespondToSelector:@selector(initWithViewController:)] ||
        ![sourceClass instancesRespondToSelector:@selector(refreshLicenseStatusWithCompletion:)]) {
        puts("POMLET_SILENT_REFRESH unavailable=1");
        record("unavailable");
        fflush(stdout);
        return;
    }

    id source = [[sourceClass alloc] initWithViewController:nil];
    if (!source) return;
    puts("POMLET_SILENT_REFRESH invoked=1");
    record("invoked");
    fflush(stdout);
    [source refreshLicenseStatusWithCompletion:^(BOOL licensed) {
        printf("POMLET_SILENT_REFRESH completed=1 licensed=%d\n", licensed);
        record(licensed ? "completed-licensed" : "completed-unlicensed");
        fflush(stdout);
        // The callback can be inline. Release only after the caller unwinds;
        // without a callback keep it alive until normal process teardown.
        dispatch_async(dispatch_get_main_queue(), ^{ [source release]; });
    }];
}
@end

__attribute__((constructor)) static void startProbe(void) {
    const char *enabled = getenv("POMLET_WORD_SILENT_REFRESH_ONCE");
    if (!enabled || strcmp(enabled, "1")) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        if (![[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.microsoft.Word"]) return;
        NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:1 target:[PomletSilentRefreshProbe class]
            selector:@selector(poll:) userInfo:nil repeats:YES];
        // Stop polling if this trial is abandoned before the trace is armed.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 180 * NSEC_PER_SEC),
            dispatch_get_main_queue(), ^{ [timer invalidate]; });
        puts("POMLET_SILENT_REFRESH armed=1");
        record("armed");
        fflush(stdout);
    });
}
