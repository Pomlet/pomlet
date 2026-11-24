#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static NSUInteger tracks, writes, cellActions, rowActions, doubleActions, changes;

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "TABLE VIEW CLICK FAIL %s\n", message);
        exit(34);
    }
}

@interface TrackingButtonCell : NSButtonCell
@end
@implementation TrackingButtonCell
- (BOOL)trackMouse:(NSEvent *)event inRect:(NSRect)rect
           ofView:(NSView *)view untilMouseUp:(BOOL)untilMouseUp {
    ++tracks;
    return YES;
}
@end

@interface ClickRows : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@end
@implementation ClickRows
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return 1; }
- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return @NO;
}
- (void)tableView:(NSTableView *)table setObjectValue:(id)value
    forTableColumn:(NSTableColumn *)column row:(NSInteger)row { ++writes; }
- (void)tableViewSelectionDidChange:(NSNotification *)notification { ++changes; }
- (void)cellAction:(id)sender { ++cellActions; }
- (void)rowAction:(id)sender { ++rowActions; }
- (void)doubleAction:(id)sender { ++doubleActions; }
@end

@interface ViewClickRows : ClickRows
@end
@implementation ViewClickRows
- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return [[[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 200, 20)] autorelease];
}
@end

static void checkClick(BOOL viewBased) {
    tracks = writes = cellActions = rowActions = doubleActions = changes = 0;
    ClickRows *rows = viewBased ? [ViewClickRows new] : [ClickRows new];
    NSTableView *table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:table.frame
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
    window.releasedWhenClosed = NO;
    window.contentView = table;
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"button archive"];
    TrackingButtonCell *cell = [[TrackingButtonCell alloc] initTextCell:@""];
    cell.target = rows;
    cell.action = @selector(cellAction:);
    column.dataCell = cell;
    column.width = 200;
    column.editable = YES;
    [table addTableColumn:column];
    table.dataSource = rows;
    table.delegate = rows;
    table.target = rows;
    table.action = @selector(rowAction:);
    table.doubleAction = @selector(doubleAction:);
    table.allowsEmptySelection = YES;
    table.allowsMultipleSelection = NO;
    [table reloadData];
    [table deselectAll:nil];
    changes = 0;
    NSPoint location = [table convertPoint:NSMakePoint(10, 5) toView:nil];
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
        location:location modifierFlags:0 timestamp:0 windowNumber:0 context:nil
        eventNumber:1 clickCount:1 pressure:1];
    [table mouseDown:down];
    if (viewBased) {
        check(table.selectedRow == 0 && changes == 1, "view row selects and notifies delegate");
        check(rowActions == 1, "view row sends table action");
        check(tracks == 0 && writes == 0 && cellActions == 0, "view row ignores archived data cell");
        NSEvent *doubleClick = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
            location:location modifierFlags:0 timestamp:1 windowNumber:0 context:nil
            eventNumber:2 clickCount:2 pressure:1];
        [table mouseDown:doubleClick];
        check(doubleActions == 1, "view row double click sends action instead of starting a cell editor");
    } else {
        check(tracks == 1 && writes == 1 && cellActions == 1, "legacy button cell still tracks, writes and acts");
        check(table.selectedRow == -1 && rowActions == 0, "legacy button click retains cell behavior");
    }
    table.delegate = nil;
    [window close];
    [window release];
    [cell release];
    [column release];
    [table release];
    [rows release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        checkClick(YES);
        checkClick(NO);
        puts("TABLE VIEW CLICK PASS view row selection and legacy button dispatch");
    }
    return 0;
}
