#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "BROWSER EMPTY LOAD FAIL %s\n", message);
        exit(36);
    }
}

@interface EmptyRoot : NSObject <NSBrowserDelegate>
@property NSUInteger requests;
@property NSUInteger rows;
@end
@implementation EmptyRoot
- (id)rootItemForBrowser:(NSBrowser *)browser { return @"Root"; }
- (NSInteger)browser:(NSBrowser *)browser numberOfChildrenOfItem:(id)item {
    ++self.requests;
    return [item isEqual:@"Root"] ? self.rows : 0;
}
- (id)browser:(NSBrowser *)browser child:(NSInteger)index ofItem:(id)item { return @"Entry"; }
- (BOOL)browser:(NSBrowser *)browser isLeafItem:(id)item { return YES; }
- (id)browser:(NSBrowser *)browser objectValueForItem:(id)item { return item; }
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        EmptyRoot *model = [EmptyRoot new];
        NSBrowser *browser = [[NSBrowser alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
        browser.delegate = model;
        browser.maxVisibleColumns = 1;
        check(!browser.isLoaded, "new browser starts unloaded");
        [browser viewWillDraw];
        check(model.requests == 1, "first draw loads empty root once");
        for (NSUInteger draw = 0; draw < 5; ++draw)
            [browser viewWillDraw];
        check(model.requests == 1, "empty root stays loaded across redraws");
        check(browser.isLoaded, "empty root reports loaded");

        model.rows = 1;
        [browser reloadColumn:0];
        check(model.requests == 2, "explicit column reload refreshes the model");
        check([[browser itemAtRow:0 inColumn:0] isEqual:@"Entry"], "reload populates newly available entry");
        [browser viewWillDraw];
        check(model.requests == 2, "populated draw does not reload");
        model.rows = 0;
        [browser loadColumnZero];
        check(model.requests == 3 && browser.isLoaded, "explicit root reload can return to empty");
        [browser viewWillDraw];
        check(model.requests == 3, "reloaded empty root stays loaded");
        browser.delegate = nil;
        [browser release];
        [model release];
        puts("BROWSER EMPTY LOAD PASS empty redraw caching and explicit model refresh");
    }
    return 0;
}
