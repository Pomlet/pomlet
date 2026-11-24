#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static void checkOwners(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        assert(item.menu == menu);
        if (item.submenu != nil) {
            assert(item.submenu.supermenu == menu);
            checkOwners(item.submenu);
        }
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSMenu *original = [[[NSMenu alloc] initWithTitle:@"Fixture"] autorelease];
        NSMenuItem *branch = [original addItemWithTitle:@"Branch" action:NULL keyEquivalent:@""];
        branch.submenu = [[[NSMenu alloc] initWithTitle:@"Child"] autorelease];
        NSMenuItem *nested = [branch.submenu addItemWithTitle:@"Nested" action:NULL keyEquivalent:@""];
        nested.submenu = [[[NSMenu alloc] initWithTitle:@"Grandchild"] autorelease];
        [nested.submenu addItemWithTitle:@"Leaf" action:NULL keyEquivalent:@""];
        checkOwners(original);
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:original];
        assert(archive != nil);
        NSMenu *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
        assert(decoded != nil && decoded != original);
        checkOwners(decoded);
        NSMenuItem *decodedBranch = [decoded itemAtIndex:0];
        NSMenuItem *leaf = [[[[decodedBranch submenu] itemAtIndex:0] submenu] itemAtIndex:0];
        [leaf retain];
        NSMenu *leafMenu = [[leaf menu] retain];
        [leafMenu removeItem:leaf];
        assert(leaf.menu == nil && leafMenu.numberOfItems == 0);
        [leafMenu addItem:leaf];
        checkOwners(decoded);
        [leafMenu release];
        [leaf release];
        checkOwners(original);
        puts("MENU ARCHIVE OWNERSHIP PASS nested parent links and decoded item mutation");
    }
    return 0;
}
