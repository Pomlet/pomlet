#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>

#import "OfficeOAuthOwned.h"

// Office's initializer, public delegate, classifier and cancel policy execute.
// The final application completion is recorded without starting authentication.

@interface OwnedBrowserView : NSView
@property(nonatomic, assign) id navigationDelegate;
@property(nonatomic, assign) id UIDelegate;
@end
@implementation OwnedBrowserView
@synthesize navigationDelegate, UIDelegate;
@end

@interface OwnedNavigationAction : NSObject
@property(nonatomic, retain) NSURLRequest *request;
@end
@implementation OwnedNavigationAction
@synthesize request;
- (NSInteger)navigationType { return -1; }
- (void)dealloc { [request release]; [super dealloc]; }
@end

static NSURL *completedURL;
static unsigned completions;

static void ownedComplete(id self, SEL selector, NSURL *url, NSError *error)
{
    ++completions;
    [completedURL release];
    completedURL = [url retain];
}

int main(void)
{
    alarm(20);
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class actual = [bundle load] ? NSClassFromString(@"MSAIOAuth2EmbeddedWebviewController") : Nil;
        if (!actual) return 2;

        [NSApplication sharedApplication];
        Class fixture = objc_allocateClassPair(actual, "OwnedOfficeOAuthDelegate", 0);
        if (!fixture || !class_addMethod(fixture, @selector(endWebAuthWithURL:error:),
                (IMP)ownedComplete, "v@:@@")) return 3;
        objc_registerClassPair(fixture);

        NSURL *end = [NSURL URLWithString:@"https://example.invalid/owned-callback"];
        OwnedBrowserView *view = [[[OwnedBrowserView alloc] initWithFrame:NSMakeRect(0, 0, 580, 672)] autorelease];
        id controller = ownedOAuthController(fixture,
            [NSURL URLWithString:@"https://example.invalid/owned-authorize"], end, view);
        if (!controller) return 4;

        NSArray *targets = @[
            @"https://example.invalid/owned-callback?code=owned%2Bcode%3D%26%25&state=owned%2Fstate",
            @"https://example.invalid/owned-callback?error=access_denied&state=owned-state",
            @"https://example.invalid/owned-authorize",
            @"https://other.invalid/owned-callback?code=owned-code"
        ];
        BOOL callbacks = YES, ordinary = YES;
        for (NSUInteger index = 0; index < targets.count; ++index) {
            OwnedNavigationAction *action = [[[OwnedNavigationAction alloc] init] autorelease];
            action.request = [NSURLRequest requestWithURL:[NSURL URLWithString:targets[index]]];
            unsigned before = completions;
            __block unsigned decisions = 0;
            __block NSInteger policy = -1;
            [controller webView:view decidePolicyForNavigationAction:action decisionHandler:^(NSInteger choice) {
                ++decisions;
                policy = choice;
            }];
            if (index < 2) {
                callbacks &= decisions == 1 && policy == 0 && completions == before + 1 &&
                    [completedURL.absoluteString isEqualToString:targets[index]];
            } else {
                ordinary &= decisions == 1 && policy == 1 && completions == before;
            }
        }
        [controller release];
        [completedURL release];
        completedURL = nil;
        printf("OFFICE OAUTH DELEGATE initialized=1 callbackCompletion=%d ordinaryAllowed=%d\n", callbacks, ordinary);
        return callbacks && ordinary ? 0 : 5;
    }
}
