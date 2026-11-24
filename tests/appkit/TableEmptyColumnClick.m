#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface RowsWithoutColumns : NSObject <NSTableViewDataSource>
@end
@implementation RowsWithoutColumns
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return 2; }
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        RowsWithoutColumns *source = [RowsWithoutColumns new];
        NSTableView *table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:table.frame
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        window.releasedWhenClosed = NO;
        window.contentView = table;
        table.dataSource = source;
        table.allowsEmptySelection = YES;
        assert(table.numberOfRows == 2 && table.numberOfColumns == 0);
        NSPoint location = [table convertPoint:NSMakePoint(5, 5) toView:nil];
        NSEvent *click = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
            location:location modifierFlags:0 timestamp:0 windowNumber:0 context:nil
            eventNumber:0 clickCount:1 pressure:1];
        [table mouseDown:click];
        assert(table.clickedColumn == -1 && table.clickedRow == 0);
        assert(table.selectedRow == -1);

        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"narrow"];
        column.minWidth = 0;
        column.width = 1;
        [table addTableColumn:column];
        [table mouseDown:click];
        assert(table.clickedColumn == -1 && table.selectedRow == -1);
        [column release];

        [window close];
        [window release];
        [table release];
        [source release];
    }
    puts("TABLE EMPTY COLUMN CLICK PASS row without columns ignores click");
}
