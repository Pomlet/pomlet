#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

@interface ItemRowsDelegate : NSObject <NSBrowserDelegate>
@end
@implementation ItemRowsDelegate
- (id)rootItemForBrowser:(NSBrowser *)browser { return @"Root"; }
- (NSInteger)browser:(NSBrowser *)browser numberOfChildrenOfItem:(id)item {
    return [item isEqual:@"Root"] ? 2 : [item isEqual:@"Folder"] ? 1 : 0;
}
- (id)browser:(NSBrowser *)browser child:(NSInteger)index ofItem:(id)item {
    return [item isEqual:@"Root"] ? [@[@"Folder", @"File"] objectAtIndex:index] : @"Child";
}
- (BOOL)browser:(NSBrowser *)browser isLeafItem:(id)item { return ![item isEqual:@"Folder"]; }
- (id)browser:(NSBrowser *)browser objectValueForItem:(id)item { return [@"Label: " stringByAppendingString:item]; }
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "BROWSER ITEMS FAIL %s\n", message);
        exit(26);
    }
}
static BOOL near(CGFloat a, CGFloat b) { return fabs(a - b) < 0.001; }

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSBrowser *browser = [[NSBrowser alloc] initWithFrame:NSMakeRect(0, 0, 600, 300)];
        check([browser respondsToSelector:@selector(setRowHeight:)], "row height API exists");
        BOOL rejectedMatrixHeight = NO;
        @try { (void)browser.rowHeight; } @catch (NSException *error) { rejectedMatrixHeight = YES; }
        check(rejectedMatrixHeight, "matrix-mode row heights are rejected");
        ItemRowsDelegate *delegate = [ItemRowsDelegate new];
        browser.delegate = delegate;
        browser.maxVisibleColumns = 2;
        browser.allowsEmptySelection = YES;
        [browser loadColumnZero];
        check([[browser parentForItemsInColumn:0] isEqual:@"Root"], "optional root item is used");
        check([[browser itemAtRow:0 inColumn:0] isEqual:@"Folder"] &&
              [[browser itemAtRow:1 inColumn:0] isEqual:@"File"], "item delegate populates root rows");
        browser.rowHeight = 17.1;
        check(near(browser.rowHeight, 17.1) && near([browser frameOfRow:0 inColumn:0].size.height, 17),
              "fractional setting retains value and aligns row pixels");
        browser.rowHeight = 17.9;
        check(near(browser.rowHeight, 17.9) && near([browser frameOfRow:0 inColumn:0].size.height, 18),
              "row layout rounds up past the half pixel");
        BOOL rejected = NO;
        @try { browser.rowHeight = 0; } @catch (NSException *error) { rejected = YES; }
        check(rejected && near(browser.rowHeight, 17.9), "invalid height preserves previous value");
        [browser selectRow:0 inColumn:0];
        check(browser.lastColumn == 1 && [[browser parentForItemsInColumn:1] isEqual:@"Folder"],
              "selecting branch loads its child column");
        check([[browser itemAtRow:0 inColumn:1] isEqual:@"Child"], "child lookup returns model item");
        browser.rowHeight = 24;
        NSRect row0 = [browser frameOfRow:0 inColumn:0];
        NSRect row1 = [browser frameOfRow:1 inColumn:0];
        check(near(row0.size.height, 24) && near(row1.size.height, 24) &&
              near(fabs(row1.origin.y - row0.origin.y), 24), "height change updates existing row geometry");
        check(near([browser frameOfRow:0 inColumn:1].size.height, 24), "height change updates child column");
        // The Darling renderer uses matrices internally; modern native AppKit does not.
        NSMatrix *matrix = [browser matrixInColumn:0];
        if (matrix) {
            check([[[matrix cellAtRow:0 column:0] objectValue] isEqual:@"Label: Folder"],
                  "renderer receives the delegate display value");
        }
        [browser selectRow:1 inColumn:0];
        check(browser.lastColumn == 0, "selecting leaf removes child column");
        [browser loadColumnZero];
        check([[browser itemAtRow:1 inColumn:0] isEqual:@"File"], "root can be reloaded");
        [browser release];
        [delegate release];
        puts("BROWSER ITEMS PASS model, root, selection, fractional heights and live row geometry");
    }
    return 0;
}
