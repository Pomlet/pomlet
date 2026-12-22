#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSMediaLibraryBrowserController *browser = [NSMediaLibraryBrowserController sharedMediaLibraryBrowserController];
        assert(browser != nil);
        assert(browser == [NSMediaLibraryBrowserController sharedMediaLibraryBrowserController]);

        BOOL visible = [browser isVisible];
        [browser togglePanel:nil];
        assert([browser isVisible] == !visible);
        [browser togglePanel:nil];
        assert([browser isVisible] == visible);

        [browser setMediaLibraries:NSMediaLibraryImage];
        assert([browser mediaLibraries] == NSMediaLibraryImage);
        [browser setFrame:NSMakeRect(10, 20, 300, 400)];
        assert(NSEqualRects([browser frame], NSMakeRect(10, 20, 300, 400)));

        printf("Media library browser: PASS\n");
    }
    return 0;
}
