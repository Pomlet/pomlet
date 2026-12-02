#import <AppKit/AppKit.h>
#import <AuthenticationServices/AuthenticationServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

@interface BrowserPresentation : NSObject <ASWebAuthenticationPresentationContextProviding> {
    NSWindow *_window;
}
@end
@implementation BrowserPresentation
- (instancetype)init {
    if ((self = [super init]))
        _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 160, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
    return self;
}
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
    return _window;
}
- (void)dealloc { [_window release]; [super dealloc]; }
@end

@interface CancelingPresentation : BrowserPresentation {
    unsigned _calls, _cancelAt;
}
- (instancetype)initWithCancellationCall:(unsigned)call;
@end
@implementation CancelingPresentation
- (instancetype)initWithCancellationCall:(unsigned)call {
    if ((self = [super init])) _cancelAt = call;
    return self;
}
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
    if (++_calls == _cancelAt) [session cancel];
    return [super presentationAnchorForWebAuthenticationSession:session];
}
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SYSTEM BROWSER FAIL %s\n", message);
        exit(1);
    }
}

static ASWebAuthenticationSession *newSession(ASWebAuthenticationSessionCompletionHandler completion) {
    return [[ASWebAuthenticationSession alloc]
        initWithURL:[NSURL URLWithString:@"https://example.test/success"]
        callbackURLScheme:@"pomlet-auth" completionHandler:completion];
}

int main(int argc, char **argv) {
    struct rlimit noCore = {0, 0};
    setrlimit(RLIMIT_CORE, &noCore);
    alarm(15);
    if (argc != 2) return 2;
    const char *scenario = argv[1];

    @autoreleasepool {
        [NSApplication sharedApplication];
        __block unsigned completions = 0;
        __block BOOL success = NO, mainThread = NO, canceled = NO;
        ASWebAuthenticationSession *session = newSession(^(NSURL *URL, NSError *error) {
            completions++;
            mainThread = [NSThread isMainThread];
            success = !error && [[URL absoluteString] isEqualToString:
                @"pomlet-auth://done?code=owned-only"];
            canceled = !URL && [error.domain isEqualToString:ASWebAuthenticationSessionErrorDomain]
                && error.code == ASWebAuthenticationSessionErrorCodeCanceledLogin;
        });
        check(session != nil, "valid initializer");
        check(!session.prefersEphemeralWebBrowserSession, "persistent default");
        check(!session.canStart && ![session start], "missing presentation rejects without consuming session");
        BrowserPresentation *presentation = [BrowserPresentation new];
        session.presentationContextProvider = presentation;

        if (!strcmp(scenario, "cancel-presentation") || !strcmp(scenario, "cancel-start-presentation")) {
            unsigned call = !strcmp(scenario, "cancel-presentation") ? 1 : 2;
            CancelingPresentation *canceling = [[CancelingPresentation alloc] initWithCancellationCall:call];
            session.presentationContextProvider = canceling;
            if (call == 2) check(session.canStart, "preflight succeeds before delegate cancels start");
            check(![session start] && !session.canStart && !completions,
                "delegate cancellation prevents launching or completion");
            [canceling release];
            [presentation release];
            [session release];
            puts("SYSTEM BROWSER PASS presentation cancellation");
            return 0;
        }

        if (!strcmp(scenario, "properties")) {
            @autoreleasepool {
                check(session.canStart, "configured endpoint and presentation are startable");
                session.prefersEphemeralWebBrowserSession = YES;
                check(!session.canStart && ![session start], "ephemeral is explicitly unsupported");
                session.prefersEphemeralWebBrowserSession = NO;
                check(session.canStart, "failed start remains retryable");
            }
            [presentation release];
            presentation = nil;
            check(session.presentationContextProvider == nil && !session.canStart, "presentation reference is weak");
            check(completions == 0, "synchronous rejection has no completion");
            [session cancel];
            check(![session start], "cancel before start is final");
            [session release];
            puts("SYSTEM BROWSER PASS properties, weak context, unsupported ephemeral, retry and pre-start cancel");
            return 0;
        }
        if (!strcmp(scenario, "unavailable")) {
            check(!session.canStart && ![session start] && !completions, "missing broker is a synchronous rejection");
            [session release];
            [presentation release];
            puts("SYSTEM BROWSER PASS unavailable");
            return 0;
        }

        check(session.canStart, "session can start");
        BOOL started = [session start];
        check(started && !session.canStart && ![session start], "accepted start is one-shot");
        if (!strcmp(scenario, "cancel")) {
            [session performSelector:@selector(cancel) withObject:nil afterDelay:0.1];
        } else if (!strcmp(scenario, "release")) {
            [session release];
            session = nil;
        }
        BOOL silent = !strcmp(scenario, "cancel") || !strcmp(scenario, "release");
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:silent ? 0.5 : 6];
        while ([deadline timeIntervalSinceNow] > 0 && (silent || completions == 0))
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        BOOL passed = silent ? completions == 0 :
            completions == 1 && mainThread && (!strcmp(scenario, "success") ? success : canceled);
        [session cancel];
        check(!session || ![session start], "terminal state is one-shot");
        printf("SYSTEM BROWSER result scenario=%s started=%d completions=%u success=%d main=%d passed=%d\n",
            scenario, started, completions, success, mainThread, passed);
        [session release];
        [presentation release];
        return passed ? 0 : 1;
    }
}
