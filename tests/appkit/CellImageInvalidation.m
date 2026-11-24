#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface ImageControl : NSControl
@property NSUInteger updates;
@end
@implementation ImageControl
- (void)updateCell:(NSCell *)cell { self.updates++; }
@end

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    ImageControl *control = [[ImageControl alloc] initWithFrame:NSMakeRect(0,0,32,32)];
    NSActionCell *cell = [NSActionCell new];
    cell.controlView = control;
    NSImage *first = [[NSImage alloc] initWithSize:NSMakeSize(8,8)];
    NSImage *second = [[NSImage alloc] initWithSize:NSMakeSize(8,8)];
    control.updates = 0;

    cell.image = first;
    assert(control.updates == 1 && cell.image == first);
    cell.image = first;
    fprintf(stderr, "updates after same image assignment=%lu\n", control.updates);
    assert(control.updates == 1);
    cell.image = second;
    assert(control.updates == 2 && cell.image == second);
    cell.image = nil;
    assert(control.updates == 3 && cell.image == nil);
    cell.image = nil;
    assert(control.updates == 4);

    cell.controlView = nil;
    [cell release];
    [first release];
    [second release];
    [control release];
    puts("PASS image identity suppresses redundant control invalidation");
} }
