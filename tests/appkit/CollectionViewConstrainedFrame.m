// A collection view laid out with constraints outside a scroll view keeps the frame its
// constraints give it, even when its content is taller, and a second layout pass leaves it settled.
#import <AppKit/AppKit.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

@interface TallLayout : NSCollectionViewLayout
@end
@implementation TallLayout
- (NSSize) collectionViewContentSize {
    return NSMakeSize(200, 300);
}
- (NSArray *) layoutAttributesForElementsInRect: (NSRect) rect {
    NSCollectionViewLayoutAttributes *a =
        [NSCollectionViewLayoutAttributes layoutAttributesForItemWithIndexPath: [NSIndexPath indexPathForItem: 0
                                                                                                      inSection: 0]];
    a.frame = NSMakeRect(0, 0, 50, 40);
    return NSIntersectsRect(a.frame, rect) ? @[a] : @[];
}
@end

@interface Source : NSObject <NSCollectionViewDataSource>
@end
@implementation Source
- (NSInteger) collectionView: (NSCollectionView *) view numberOfItemsInSection: (NSInteger) section {
    return 1;
}
- (NSCollectionViewItem *) collectionView: (NSCollectionView *) view
      itemForRepresentedObjectAtIndexPath: (NSIndexPath *) path {
    NSCollectionViewItem *item = [[[NSCollectionViewItem alloc] init] autorelease];
    item.view = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
    return item;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 200)
                                                       styleMask: NSWindowStyleMaskBorderless
                                                         backing: NSBackingStoreBuffered
                                                           defer: YES];
        NSView *container = [window contentView];
        NSCollectionView *view = [[[NSCollectionView alloc] initWithFrame: NSZeroRect] autorelease];
        Source *source = [[[Source alloc] init] autorelease];
        view.collectionViewLayout = [[[TallLayout alloc] init] autorelease];
        view.dataSource = source;
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [container addSubview: view];
        [NSLayoutConstraint activateConstraints: @[
            [view.leadingAnchor constraintEqualToAnchor: container.leadingAnchor],
            [view.topAnchor constraintEqualToAnchor: container.topAnchor],
            [view.widthAnchor constraintEqualToConstant: 200],
            [view.heightAnchor constraintEqualToConstant: 100],
        ]];

        [container layoutSubtreeIfNeeded];
        check(NSEqualSizes(view.frame.size, NSMakeSize(200, 100)), "constraints decide the frame");
        check([[view visibleItems] count] == 1, "items are shown");
        check(![view needsLayout] && ![container needsLayout], "layout settles");

        [container layoutSubtreeIfNeeded];
        check(NSEqualSizes(view.frame.size, NSMakeSize(200, 100)), "a second pass keeps the frame");
        check(![view needsLayout], "the second pass settles");
    }
    printf("PASS CollectionViewConstrainedFrame (%u checks)\n", checks);
    return 0;
}
