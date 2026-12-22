#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "MENU ITEM SET MENU FAIL %s\n", message);
        exit(21);
    }
}

@interface RecordingItem : NSMenuItem
@property(nonatomic, retain) NSMutableArray *owners;
@end

@implementation RecordingItem
- (void)setMenu:(NSMenu *)menu {
    [self.owners addObject:menu ?: (id)[NSNull null]];
    [super setMenu:menu];
}

- (void)dealloc {
    [_owners release];
    [super dealloc];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        check([NSMenuItem instancesRespondToSelector:@selector(setMenu:)], "items respond to setMenu:");

        NSMenu *menu = [[[NSMenu alloc] initWithTitle:@"File"] autorelease];
        NSMenuItem *item = [[[NSMenuItem alloc] initWithTitle:@"Save As" action:NULL keyEquivalent:@""] autorelease];
        NSUInteger retains = [menu retainCount];
        [item performSelector:@selector(setMenu:) withObject:menu];
        check(item.menu == menu, "the setter stores the menu");
        check([menu retainCount] == retains, "the item does not retain its menu");
        check(menu.numberOfItems == 0, "setting the menu does not add the item");
        item.menu = nil;
        check(item.menu == nil, "the setter clears the menu");

        NSMenuItem *branch = [[[NSMenuItem alloc] initWithTitle:@"Open Recent" action:NULL keyEquivalent:@""] autorelease];
        NSMenu *submenu = [[[NSMenu alloc] initWithTitle:@"Open Recent"] autorelease];
        branch.submenu = submenu;
        branch.menu = menu;
        check(submenu.supermenu == menu, "a submenu follows its item's menu");

        RecordingItem *recording = [[[RecordingItem alloc] initWithTitle:@"Export" action:NULL keyEquivalent:@""] autorelease];
        recording.owners = [NSMutableArray array];
        [menu addItem:recording];
        [menu removeItem:recording];
        [menu insertItem:recording atIndex:0];
        NSArray *expected = @[menu, [NSNull null], menu];
        check([recording.owners isEqualToArray:expected], "the menu sets itself through the public setter");
        check(recording.menu == menu, "an inserted item reports its menu");

        puts("MENU ITEM SET MENU PASS public setter, no retain, submenu link and menu updates through the setter");
    }
    return 0;
}
