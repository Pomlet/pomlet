// A collection view that is a scroll view's document view and lays itself out with Auto Layout
// (translatesAutoresizingMaskIntoConstraints NO), inside a scroll view laid out with constraints, but
// without any constraint on its own size keeps the size
// it gives itself for its content: a layout pass leaves an underconstrained view where it is instead
// of shrinking it to nothing, which the collection view would undo on every display cycle.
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
    return NSMakeSize(80, 700);
}
- (NSArray *) layoutAttributesForElementsInRect: (NSRect) rect {
    NSCollectionViewLayoutAttributes *a =
        [NSCollectionViewLayoutAttributes layoutAttributesForItemWithIndexPath: [NSIndexPath indexPathForItem: 0
                                                                                                      inSection: 0]];
    a.frame = NSMakeRect(0, 0, 80, 60);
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

@interface CountingCollectionView : NSCollectionView
@property unsigned resizes;
@end
@implementation CountingCollectionView
- (void) setFrameSize: (NSSize) size {
    if (!NSEqualSizes(size, [self frame].size))
        ++self.resizes;
    [super setFrameSize: size];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 100, 300)
                                                       styleMask: NSWindowStyleMaskBorderless
                                                         backing: NSBackingStoreBuffered
                                                           defer: YES];
        NSView *container = [window contentView];
        NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSZeroRect] autorelease];
        scroll.translatesAutoresizingMaskIntoConstraints = NO;
        CountingCollectionView *view = [[[CountingCollectionView alloc] initWithFrame: NSZeroRect] autorelease];
        Source *source = [[[Source alloc] init] autorelease];
        view.collectionViewLayout = [[[TallLayout alloc] init] autorelease];
        view.dataSource = source;
        view.translatesAutoresizingMaskIntoConstraints = NO;
        scroll.documentView = view;
        [container addSubview: scroll];
        [NSLayoutConstraint activateConstraints: @[
            [scroll.leadingAnchor constraintEqualToAnchor: container.leadingAnchor],
            [scroll.trailingAnchor constraintEqualToAnchor: container.trailingAnchor],
            [scroll.topAnchor constraintEqualToAnchor: container.topAnchor],
            [scroll.bottomAnchor constraintEqualToAnchor: container.bottomAnchor],
        ]];

        [container layoutSubtreeIfNeeded];
        [container layoutSubtreeIfNeeded];
        check(view.frame.size.height == 700, "the collection view is as tall as its content");
        check(view.frame.size.width > 0, "the collection view is not shrunk to nothing");
        check([[view visibleItems] count] == 1, "items are shown");

        unsigned before = view.resizes;
        for (int pass = 0; pass < 3; ++pass) {
            [container setNeedsLayout: YES];
            [container layoutSubtreeIfNeeded];
            [view layoutSubtreeIfNeeded];
        }
        check(view.resizes == before, "later passes leave its size alone");
        check(view.frame.size.height == 700, "and it keeps its content size");
    }
    printf("PASS CollectionViewUnconstrainedDocument (%u checks)\n", checks);
    return 0;
}
