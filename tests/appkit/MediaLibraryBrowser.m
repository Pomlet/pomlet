#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

// The build SDK lacks this header; the declarations follow the macOS SDK.
typedef NS_OPTIONS(NSUInteger, NSMediaLibrary) {
    NSMediaLibraryAudio = 1UL << 0,
    NSMediaLibraryImage = 1UL << 1,
    NSMediaLibraryMovie = 1UL << 2
};

@interface NSMediaLibraryBrowserController : NSObject
+ (NSMediaLibraryBrowserController *)sharedMediaLibraryBrowserController;
@property (getter=isVisible) BOOL visible;
@property NSRect frame;
@property NSMediaLibrary mediaLibraries;
- (void)togglePanel:(id)sender;
@end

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
