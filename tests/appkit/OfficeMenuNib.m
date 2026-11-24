#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface NSObject (NativeMenuOwnerFixture)
- (NSMenu *)sharedMainMenu;
- (NSMenuItem *)sharedAppMenuItem;
- (NSMenuItem *)sharedEditMenuItem;
- (NSMenuItem *)sharedViewMenuItem;
- (NSMenuItem *)sharedWindowMenuItem;
- (NSMenuItem *)sharedHelpMenuItem;
@end

@interface OfficeMenuOwner : NSObject {
@public
    NSMenu *sharedMainMenu;
    NSUInteger outletChanges;
    BOOL awoke;
}
@end

@implementation OfficeMenuOwner
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
    change:(NSDictionary *)change context:(void *)context {
    assert(!awoke);
    assert([change objectForKey:NSKeyValueChangeNewKey] == sharedMainMenu);
    ++outletChanges;
}
- (void)awakeFromNib {
    awoke = YES;
}
@end

static void checkOwners(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        assert(item.menu == menu);
        if (item.submenu != nil) {
            assert(item.submenu.supermenu == menu);
            checkOwners(item.submenu);
        }
    }
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSMenu *previous = [[[NSMenu alloc] initWithTitle:@"Previous"] autorelease];
        [previous addItemWithTitle:@"Previous" action:NULL keyEquivalent:@""];
        NSApp.mainMenu = previous;
        NSString *path = @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso99.framework/Versions/A/Resources/OUIOfficeSpaceBundle.bundle/Contents/Resources/Base.lproj/MainMenu.nib";
        NSNib *nib = [[[NSNib alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]] autorelease];
        assert(nib != nil);
        OfficeMenuOwner *owner = [[[OfficeMenuOwner alloc] init] autorelease];
        [owner addObserver:owner forKeyPath:@"sharedMainMenu"
            options:NSKeyValueObservingOptionNew context:NULL];
        NSArray *objects = nil;
        assert([nib instantiateWithOwner:owner topLevelObjects:&objects]);
        NSMenu *menu = owner->sharedMainMenu;
        printf("OFFICE MENU NIB loaded=%d installed=%d previous=%d items=%lu changes=%lu\n",
            menu != nil, NSApp.mainMenu == menu, NSApp.mainMenu == previous,
            (unsigned long)menu.numberOfItems, (unsigned long)owner->outletChanges);
        assert(menu != nil);
        assert(NSApp.mainMenu == menu);
        assert(menu.numberOfItems == 5);
        checkOwners(menu);
        assert(owner->awoke && owner->outletChanges == 1);
        [owner removeObserver:owner forKeyPath:@"sharedMainMenu"];
        assert([[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso99.framework"] load]);
        Class nativeClass = NSClassFromString(@"OUINibMenuController");
        assert(nativeClass != Nil);
        id native = [[[nativeClass alloc] init] autorelease];
        assert([nib instantiateWithOwner:native topLevelObjects:NULL]);
        NSMenu *nativeMenu = [native sharedMainMenu];
        assert(nativeMenu != nil && nativeMenu == NSApp.mainMenu);
        NSMenuItem *items[] = {[native sharedAppMenuItem], [native sharedEditMenuItem],
            [native sharedViewMenuItem], [native sharedWindowMenuItem], [native sharedHelpMenuItem]};
        for (NSUInteger i = 0; i < 5; i++) {
            fprintf(stderr, "NATIVE MENU OUTLET index=%lu present=%d owner=%d\n",
                (unsigned long)i, items[i] != nil, items[i].menu == nativeMenu);
            assert(items[i] != nil && items[i].menu == nativeMenu);
        }
        checkOwners(nativeMenu);
        puts("OFFICE MENU NIB PASS replacement, outlet observation, native owner and parent links");
    }
    return 0;
}
