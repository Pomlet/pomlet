#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface RowModel : NSObject <NSTableViewDataSource> { @public NSMutableArray *items; NSUInteger notifications; }
@end
@implementation RowModel
- (id)init { if ((self = [super init])) items = [@[@"A", @"B", @"C", @"D", @"E", @"F"] mutableCopy]; return self; }
- (void)dealloc { [items release]; [super dealloc]; }
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return items.count; }
- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row { return [items objectAtIndex:row]; }
- (void)selectionChanged:(NSNotification *)notification { notifications++; }
@end

int main(void) {
    @autoreleasepool {
        RowModel *model = [RowModel new];
        NSTableView *table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        [table setDataSource:model];
        [table selectRowIndexes:[NSIndexSet indexSetWithIndex:3] byExtendingSelection:NO];
        [[NSNotificationCenter defaultCenter] addObserver:model selector:@selector(selectionChanged:)
            name:NSTableViewSelectionDidChangeNotification object:table];
        [table beginUpdates];
        [model->items removeObjectAtIndex:4];
        [model->items removeObjectAtIndex:1];
        NSMutableIndexSet *indexes = [NSMutableIndexSet indexSetWithIndex:1];
        [indexes addIndex:4];
        [table removeRowsAtIndexes:indexes withAnimation:NSTableViewAnimationEffectNone];
        assert(table.numberOfRows == 4 && table.selectedRow == 2 && model->notifications == 0);
        [model->items insertObject:@"X" atIndex:1];
        [model->items insertObject:@"Y" atIndex:4];
        [table insertRowsAtIndexes:indexes withAnimation:NSTableViewAnimationEffectNone];
        assert(table.numberOfRows == 6 && table.selectedRow == 3 && model->notifications == 0);
        id moved = [[model->items objectAtIndex:3] retain];
        [model->items removeObjectAtIndex:3];
        [model->items insertObject:moved atIndex:0];
        [moved release];
        [table moveRowAtIndex:3 toIndex:0];
        assert(table.selectedRow == 0 && model->notifications == 0);
        [table endUpdates];
        assert(table.numberOfRows == 6 && table.selectedRow == 0 && model->notifications == 1);
        assert([[model->items objectAtIndex:table.selectedRow] isEqual:@"D"]);
        moved = [[model->items objectAtIndex:0] retain];
        [model->items removeObjectAtIndex:0];
        [model->items insertObject:moved atIndex:5];
        [moved release];
        [table moveRowAtIndex:0 toIndex:5];
        assert(table.selectedRow == 5 && model->notifications == 2);
        [model->items removeAllObjects];
        [table removeRowsAtIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 6)] withAnimation:0];
        assert(table.numberOfRows == 0 && table.selectedRow == -1 && model->notifications == 3);
        BOOL rejected = NO;
        @try { [table removeRowsAtIndexes:[NSIndexSet indexSetWithIndex:0] withAnimation:0]; }
        @catch (NSException *exception) { rejected = YES; }
        assert(rejected && table.numberOfRows == 0);
        [[NSNotificationCenter defaultCenter] removeObserver:model];
        [table release];
        [model release];
    }
    puts("TABLE ROW UPDATES PASS insert, remove, move, selection, deferred notification and empty bounds");
}
