#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc == 2 && dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL));
        [NSApplication sharedApplication];
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [@"pomlet-code-identifiers-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
        setenv("DARLING_WEBVIEW_SELECTOR_LOG", path.fileSystemRepresentation, 1);
        WKWebView *view = [[NSClassFromString(@"WKWebView") alloc] initWithFrame:NSZeroRect];
        for (NSUInteger index = 0; index < 100; index++)
            [view setHidden:(index & 1) != 0];
        [view performSelector:NSSelectorFromString(@"_pomletUnimplementedProbe:") withObject:@"POMLET_PRIVATE_TEST_PAYLOAD"];
        NSString *log = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
        assert(log);
        BOOL recorded = [log rangeOfString:@"WKWebView _pomletUnimplementedProbe:\n"].location != NSNotFound;
        BOOL private = [log rangeOfString:@"POMLET_PRIVATE_TEST_PAYLOAD"].location == NSNotFound;
        unsetenv("DARLING_WEBVIEW_SELECTOR_LOG");
        [view release];
        unlink(path.fileSystemRepresentation);
        printf("WEBVIEW IDENTIFIERS stubAfterNoise=%d noArguments=%d\n", recorded, private);
        return recorded && private ? 0 : 1;
    }
}
