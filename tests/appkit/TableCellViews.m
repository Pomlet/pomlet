#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static unsigned draws;
static unsigned allocations;
@interface PaintedCell : NSTextField
@end
@implementation PaintedCell
- (void)drawRect:(NSRect)rect {
    draws++;
    [[NSColor redColor] setFill];
    NSRectFill(self.bounds);
}
@end

@interface CellNib : NSNib { @public id suppliedOwner; }
@end
@implementation CellNib
- (BOOL)instantiateWithOwner:(id)owner topLevelObjects:(NSArray **)objects {
    suppliedOwner = owner;
    *objects = @[[[[NSView alloc] initWithFrame:NSZeroRect] autorelease]];
    return YES;
}
@end

@interface Cells : NSObject <NSTableViewDelegate, NSTableViewDataSource> { @public NSUInteger requests; BOOL reloadDuringCreation; }
@end
@implementation Cells
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return 20; }
- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    requests++;
    if (reloadDuringCreation) {
        reloadDuringCreation = NO;
        [table reloadData];
    }
    NSTextField *view = [table makeViewWithIdentifier:@"painted" owner:self];
    if (view == nil) {
        allocations++;
        view = [[[PaintedCell alloc] initWithFrame:NSZeroRect] autorelease];
        [view setIdentifier:@"painted"];
    }
    [view setStringValue:[NSString stringWithFormat:@"row %ld", (long)row]];
    return view;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        Cells *delegate = [Cells new];
        NSTableView *table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        NSClipView *clip = [[NSClipView alloc] initWithFrame:table.frame];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:clip.frame
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        [window setReleasedWhenClosed:NO];
        [window setContentView:clip];
        [clip setDocumentView:table];
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"text"];
        [column setWidth:180];
        [table addTableColumn:column];
        [table setDataSource:delegate];
        [table setDelegate:delegate];
        assert([table viewAtColumn:0 row:0 makeIfNecessary:NO] == nil && delegate->requests == 0);
        NSTextField *cell = [table viewAtColumn:0 row:0 makeIfNecessary:YES];
        assert(cell && [cell.stringValue isEqual:@"row 0"]);
        assert([table viewAtColumn:0 row:0 makeIfNecessary:NO] == cell && delegate->requests == 1);
        assert([cell.superview isKindOfClass:[NSTableRowView class]] && cell.superview.superview == table);
        NSTableRowView *rowView = (NSTableRowView *)cell.superview;
        assert(rowView.numberOfColumns == 1 && [rowView viewAtColumn:0] == cell);
        assert([rowView viewAtColumn:-1] == nil && [rowView viewAtColumn:1] == nil);
        assert([table rowForView:cell] == 0 && [table columnForView:cell] == 0);
        assert(cell.frame.size.width > 0 && cell.frame.size.height > 0);
        assert([table viewAtColumn:0 row:19 makeIfNecessary:NO] == nil);
        NSBitmapImageRep *image = [table bitmapImageRepForCachingDisplayInRect:NSMakeRect(0, 0, 200, 100)];
        [table cacheDisplayInRect:NSMakeRect(0, 0, 200, 100) toBitmapImageRep:image];
        unsigned char *pixel = image.bitmapData + 5 * image.bytesPerRow + 5 * 4;
        assert(draws > 0 && pixel[0] > 250 && pixel[1] < 5 && pixel[2] < 5);
        // A view made for a row that is not shown stays in place (upstream appkit-table-view-reuse,
        // a318b51d6); the old expectation that the table drops it had no native evidence.
        NSView *hidden = [table viewAtColumn:0 row:19 makeIfNecessary:YES];
        assert(hidden != nil && [table viewAtColumn:0 row:19 makeIfNecessary:NO] == hidden);
        [cell retain];
        unsigned allocated = allocations;
        [table reloadData];
        assert(cell.superview.superview == nil);
        assert([table viewAtColumn:0 row:0 makeIfNecessary:NO] == nil);
        assert([table viewAtColumn:0 row:0 makeIfNecessary:YES] != nil && allocations == allocated);
        [cell release];
        NSView *current = [[table viewAtColumn:0 row:0 makeIfNecessary:NO] retain];
        [clip scrollToPoint:NSMakePoint(0, 250)];
        // Rows scrolled out give their views back when the table is next drawn (NSTableView.m -drawRect:,
        // upstream appkit-table-view-reuse); the old expectation of a release on the scroll itself had no
        // native evidence.
        NSRect shown = [table visibleRect];
        [table cacheDisplayInRect:shown toBitmapImageRep:[table bitmapImageRepForCachingDisplayInRect:shown]];
        assert([table viewAtColumn:0 row:0 makeIfNecessary:NO] == nil);
        assert(current.superview.superview == nil);
        [current release];
        assert([table viewAtColumn:0 row:15 makeIfNecessary:YES] != nil);
        [clip scrollToPoint:NSZeroPoint];
        [table reloadData];
        delegate->reloadDuringCreation = YES;
        assert([table viewAtColumn:0 row:0 makeIfNecessary:YES] == nil);
        assert([table viewAtColumn:0 row:0 makeIfNecessary:YES] != nil);
        [table viewAtColumn:0 row:1 makeIfNecessary:YES];
        __block NSUInteger enumerated = 0;
        [table enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *row, NSInteger index) {
            assert([row viewAtColumn:0] != nil);
            enumerated++;
            [table reloadData];
        }];
        assert(enumerated == 1);
        BOOL rejected = NO;
        @try { [table viewAtColumn:0 row:20 makeIfNecessary:YES]; }
        @catch (NSException *exception) { rejected = YES; }
        assert(rejected);
        CellNib *nib = [CellNib new];
        [table registerNib:nib forIdentifier:@"registered"];
        assert([table.registeredNibsByIdentifier objectForKey:@"registered"] == nib);
        NSView *registered = [table makeViewWithIdentifier:@"registered" owner:delegate];
        assert(registered && [registered.identifier isEqual:@"registered"] && nib->suppliedOwner == delegate);
        [table registerNib:nil forIdentifier:@"registered"];
        assert([table makeViewWithIdentifier:@"registered" owner:delegate] == nil);
        [nib release];
        [table release];
        [clip release];
        [window close];
        [window release];
        [column release];
        [delegate release];
    }
    puts("TABLE CELL VIEWS PASS lazy creation, hierarchy, lookup, offscreen, reload and bounds");
}
