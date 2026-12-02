#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

@interface BrowserColumnDelegate : NSObject <NSBrowserDelegate>
@end
@implementation BrowserColumnDelegate
- (NSInteger)browser:(NSBrowser *)browser numberOfRowsInColumn:(NSInteger)column { return 1; }
- (void)browser:(NSBrowser *)browser willDisplayCell:(id)cell atRow:(NSInteger)row column:(NSInteger)column {
    [cell setStringValue:@"Owned test folder"];
    [cell setLeaf:NO];
}
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "BROWSER AUTOSAVE FAIL %s\n", message);
        exit(24);
    }
}
static BOOL near(CGFloat actual, CGFloat expected) { return fabs(actual - expected) < 1e-6; }

static NSBrowser *makeBrowser(id delegate) {
    NSBrowser *browser = [[NSBrowser alloc] initWithFrame:NSMakeRect(0, 0, 600, 300)];
    [browser setMaxVisibleColumns:2];
    [browser setDelegate:delegate];
    return browser;
}
static void loadTwo(NSBrowser *browser) {
    [browser loadColumnZero];
    [browser selectRow:0 inColumn:0];
    check(browser.lastColumn == 1, "two loaded browser depths");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        BrowserColumnDelegate *delegate = [BrowserColumnDelegate new];
        NSString *name = [NSString stringWithFormat:@"org.pomlet.tests.browser.%@",
                [[NSProcessInfo processInfo] globallyUniqueString]];
        NSString *key = [@"NSBrowser ColumnWidths " stringByAppendingString:name];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSBrowser *browser = makeBrowser(delegate);
        check([browser respondsToSelector:@selector(setColumnsAutosaveName:)], "column autosave API exists");
        check([browser.columnsAutosaveName isEqual:@""], "default autosave name is empty");
        check(browser.columnResizingType == NSBrowserAutoColumnResizing, "default automatic resizing");
        check(browser.defaultColumnWidth == -1 && browser.minColumnWidth == 100, "default width configuration");
        [defaults setObject:@[@120, @160] forKey:key];
        browser.columnResizingType = NSBrowserNoColumnResizing;
        NSMutableString *mutableName = [name mutableCopy];
        browser.columnsAutosaveName = mutableName;
        [mutableName appendString:@"changed"];
        [mutableName release];
        check([browser.columnsAutosaveName isEqual:name], "name is copied");
        loadTwo(browser);
        check(near([browser widthOfColumn:0], [browser columnWidthForColumnContentWidth:120]),
                "first depth restores content width");
        check(near([browser widthOfColumn:1], [browser columnWidthForColumnContentWidth:160]),
                "second depth restores content width");
        [browser setWidth:210 ofColumn:0];
        [browser setWidth:220 ofColumn:1];
        check(near([browser frameOfColumn:0].size.width, 210), "manual width updates first frame");
        check(near([browser frameOfColumn:1].size.width, 220), "manual width updates second frame");
        [browser setFrameSize:NSMakeSize(800, 300)];
        check(near([browser frameOfColumn:0].size.width, 210) && near([browser frameOfColumn:1].size.width, 220),
                "manual columns retain widths across browser resize");
        NSArray *saved = [defaults objectForKey:key];
        check(saved.count == 2 && near([saved[0] doubleValue], [browser columnContentWidthForColumnWidth:210]) &&
                near([saved[1] doubleValue], [browser columnContentWidthForColumnWidth:220]),
                "saved widths exclude column chrome");
        NSBrowser *restored = makeBrowser(delegate);
        restored.columnResizingType = NSBrowserNoColumnResizing;
        restored.columnsAutosaveName = name;
        loadTwo(restored);
        check(near([restored frameOfColumn:0].size.width, 210) && near([restored frameOfColumn:1].size.width, 220),
                "new browser restores both depth frames");
        [NSBrowser removeSavedColumnsWithAutosaveName:name];
        check([defaults objectForKey:key] == nil, "saved configuration can be removed");
        [restored release];
        [browser release];

        browser = makeBrowser(delegate);
        browser.columnResizingType = NSBrowserNoColumnResizing;
        browser.defaultColumnWidth = 180;
        loadTwo(browser);
        browser.defaultColumnWidth = 200;
        check(near([browser widthOfColumn:0], 180) && near([browser widthOfColumn:1], 180),
                "default width applies when columns are created");
        [browser release];

        browser = makeBrowser(delegate);
        loadTwo(browser);
        CGFloat automaticWidth = [browser frameOfColumn:0].size.width;
        [browser setWidth:210 ofColumn:0];
        check(near([browser widthOfColumn:0], 210) && near([browser frameOfColumn:0].size.width, automaticWidth),
                "automatic mode remembers width without changing frame");
        browser.columnResizingType = NSBrowserNoColumnResizing;
        check(near([browser frameOfColumn:0].size.width, 210), "manual mode applies remembered width");
        [browser release];
        [delegate release];
        puts("BROWSER AUTOSAVE PASS copied name, depth widths, frame layout, persistence, removal");
    }
    return 0;
}
