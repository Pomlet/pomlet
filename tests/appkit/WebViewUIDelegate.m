#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        assert(argc == 2 && dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL));
        Class type = NSClassFromString(@"WKWebView");
        if (![type instancesRespondToSelector:@selector(UIDelegate)] ||
                ![type instancesRespondToSelector:@selector(setUIDelegate:)]) {
            puts("WEBVIEW UI DELEGATE implemented=0");
            return 1;
        }
        [NSApplication sharedApplication];
        WKWebView *view = [[type alloc] initWithFrame:NSZeroRect];
        assert(view.UIDelegate == nil);
        @autoreleasepool {
            NSObject *first = [[NSObject alloc] init];
            NSObject *second = [[NSObject alloc] init];
            view.UIDelegate = (id<WKUIDelegate>)first;
            assert(view.UIDelegate == (id)first);
            view.UIDelegate = (id<WKUIDelegate>)second;
            [first release];
            assert(view.UIDelegate == (id)second);
            [second release];
        }
        assert(view.UIDelegate == nil);
        NSObject *survivor = [[NSObject alloc] init];
        view.UIDelegate = (id<WKUIDelegate>)survivor;
        [view release];
        [survivor release];
        puts("WEBVIEW UI DELEGATE implemented=1 weak=1 replacement=1 viewFirstDestruction=1");
    }
    return 0;
}
