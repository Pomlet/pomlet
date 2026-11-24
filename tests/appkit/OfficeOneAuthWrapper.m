#import <AppKit/NSApplication.h>
#import <AppKit/NSViewController.h>
#import <AppKit/NSView.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <unistd.h>

// Exercise Office's native context wrapper without starting authentication.
// Construction does not establish browser attachment, navigation or rendering.
@protocol OfficeUxWrapper
- (id)initWithHostViewController:(NSViewController *)host embedWebView:(BOOL)embed;
- (int)createOneAuthUxContext;
- (id)hostView;
- (BOOL)userCancelled;
- (void)setUserCancelled:(BOOL)cancel;
- (void)completeOrCancel:(BOOL)cancel;
@end

static unsigned destroyed;

@interface OwnedAuthHost : NSViewController
@end

@implementation OwnedAuthHost
- (void)dealloc {
    destroyed++;
    [super dealloc];
}
@end

int main(void) {
    alarm(15);
    BOOL passed = YES;
    for (unsigned embed = 0; embed < 2; embed++) {
        unsigned before = destroyed;
        @autoreleasepool {
            void *library = dlopen("/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework/Versions/A/mso30", RTLD_LAZY | RTLD_GLOBAL);
            if (!library) return 2;

            [NSApplication sharedApplication];
            Class type = NSClassFromString(@"OneAuthUXContextWrapper");
            if (!type) return 3;

            OwnedAuthHost *host = [[OwnedAuthHost alloc] initWithNibName:nil bundle:nil];
            host.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 580, 672)] autorelease];
            id<OfficeUxWrapper> wrapper = [[type alloc] initWithHostViewController:host embedWebView:embed];
            BOOL ownsHost = [wrapper hostView] == host;
            int context = [wrapper createOneAuthUxContext];
            unsigned children = (unsigned)host.view.subviews.count;

            [host release];
            BOOL retained = destroyed == before;

            [wrapper completeOrCancel:YES];
            [wrapper setUserCancelled:YES];
            BOOL cancelled = [wrapper userCancelled];
            [wrapper release];

            passed &= ownsHost && context >= 0 && retained && cancelled;
            printf("OneAuth wrapper embed=%u contextCreated=%d ownsHost=%d retained=%d cancelFlagRoundTrip=%d childViews=%u\n", embed, context >= 0, ownsHost, retained, cancelled, children);
        }
        BOOL released = destroyed == before + 1;
        passed &= released;
        printf("OneAuth wrapper embed=%u hostReleased=%d\n", embed, released);
    }
    return passed ? 0 : 1;
}
