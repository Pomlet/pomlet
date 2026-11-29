#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface Rows : NSObject <NSTableViewDataSource> { @public NSInteger count; NSUInteger reads; }
@end
@implementation Rows
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { reads++; return count; }
- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row { return @"row"; }
@end

int main(void) {
    @autoreleasepool {
        Rows *source = [Rows new];
        source->count = 2;
        NSTableView *table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        [table setAllowsEmptySelection:YES];
        [table setDataSource:source];
        assert(table.numberOfRows == 2);
        [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
        NSUInteger reads = source->reads;
        [table beginUpdates];
        [table beginUpdates];
        source->count = 5;
        [table reloadData];
        [table noteNumberOfRowsChanged];
        assert(source->reads == reads && table.numberOfRows == 2);
        [table endUpdates];
        assert(source->reads == reads);
        [table endUpdates];
        assert(table.numberOfRows == 5 && source->reads == reads + 1);
        assert(table.selectedRow == 1);
        // An unmatched endUpdates is ignored, as upstream appkit-table-batch-updates.m checks; the old claim that it
        // raises had no native evidence.
        [table endUpdates];
        assert(table.numberOfRows == 5 && source->reads == reads + 1);
        source->count = 1;
        [table reloadData];
        assert(table.numberOfRows == 1);
        assert(table.selectedRow == -1);
        [table release];
        [source release];
    }
    puts("TABLE UPDATE GROUPS PASS nested, coalesced reloads, current row count and ignored unmatched end");
}
