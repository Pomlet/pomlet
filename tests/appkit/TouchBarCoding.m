// A Touch Bar decodes from a keyed archive such as a nib, and round-trips
// through NSKeyedArchiver. The keys of the archived bar, its items and the
// responder that owns it are the ones nibs compiled by ibtool carry
// (NSNibTouchBar, NSTouchBarDefaultItemIdentifiers, NSTouchBarTemplateItems,
// NSTouchBarCustomizationIdentifier, NSTouchBarItemIdentifier,
// NSTouchBarItemVisibilityPriority, NSTouchBarItemCustomizationLabel,
// NSCustomTouchBarItemViewController).
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface ArchivedController : NSObject <NSCoding>
@end

@implementation ArchivedController
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder {
}
@end

@interface ArchivedItem : NSObject <NSCoding>
@property (copy) NSString *identifier;
@property BOOL withController;
@end

@implementation ArchivedItem
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.identifier forKey:@"NSTouchBarItemIdentifier"];
    [coder encodeFloat:self.withController ? 1000 : 0 forKey:@"NSTouchBarItemVisibilityPriority"];
    [coder encodeObject:self.withController ? @"Bold" : nil forKey:@"NSTouchBarItemCustomizationLabel"];
    [coder encodeObject:self.withController ? [[[ArchivedController alloc] init] autorelease] : nil
                 forKey:@"NSCustomTouchBarItemViewController"];
}
@end

@interface ArchivedBar : NSObject <NSCoding>
@end

@implementation ArchivedBar
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    ArchivedItem *button = [[[ArchivedItem alloc] init] autorelease];
    button.identifier = @"ZYe-KD-dvx";
    button.withController = YES;
    ArchivedItem *space = [[[ArchivedItem alloc] init] autorelease];
    space.identifier = NSTouchBarItemIdentifierFixedSpaceSmall;
    [coder encodeObject:@[@"ZYe-KD-dvx", NSTouchBarItemIdentifierFixedSpaceSmall]
                 forKey:@"NSTouchBarDefaultItemIdentifiers"];
    [coder encodeObject:[NSSet setWithObjects:button, space, nil] forKey:@"NSTouchBarTemplateItems"];
    [coder encodeObject:nil forKey:@"NSTouchBarCustomizationIdentifier"];
}
@end

@interface ArchivedView : NSView
@end

@implementation ArchivedView
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:[[[ArchivedBar alloc] init] autorelease] forKey:@"NSNibTouchBar"];
}
@end

static id roundTrip(id root, BOOL asNib) {
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initRequiringSecureCoding:NO] autorelease];
    if (asNib) {
        [archiver setClassName:@"NSView" forClass:[ArchivedView class]];
        [archiver setClassName:@"NSTouchBar" forClass:[ArchivedBar class]];
        [archiver setClassName:@"NSCustomTouchBarItem" forClass:[ArchivedItem class]];
        [archiver setClassName:@"NSViewController" forClass:[ArchivedController class]];
    }
    [archiver encodeObject:root forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingFromData:archiver.encodedData error:NULL] autorelease];
    unarchiver.requiresSecureCoding = NO;
    return [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
}

@interface Delegate : NSObject <NSTouchBarDelegate>
@end

@implementation Delegate
- (NSTouchBarItem *)touchBar:(NSTouchBar *)touchBar makeItemForIdentifier:(NSTouchBarItemIdentifier)identifier {
    return [identifier isEqual:@"made"] ? [[[NSCustomTouchBarItem alloc] initWithIdentifier:identifier] autorelease] : nil;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        NSView *view = roundTrip([[[ArchivedView alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease], YES);
        NSTouchBar *bar = view.touchBar;
        BOOL nibBar = [bar isMemberOfClass:[NSTouchBar class]] &&
            [bar.defaultItemIdentifiers isEqual:(@[@"ZYe-KD-dvx", NSTouchBarItemIdentifierFixedSpaceSmall])] &&
            bar.templateItems.count == 2 && bar.customizationIdentifier == nil;

        NSCustomTouchBarItem *button = [bar itemForIdentifier:@"ZYe-KD-dvx"];
        NSCustomTouchBarItem *space = [bar itemForIdentifier:NSTouchBarItemIdentifierFixedSpaceSmall];
        NSView *content = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 72, 30)] autorelease];
        button.viewController.view = content;
        BOOL nibItems = [button isMemberOfClass:[NSCustomTouchBarItem class]] &&
            [button.viewController isMemberOfClass:[NSViewController class]] && button.view == content &&
            button.visibilityPriority == NSTouchBarItemPriorityHigh && [button.customizationLabel isEqual:@"Bold"] &&
            [space isMemberOfClass:[NSCustomTouchBarItem class]] && space.viewController == nil &&
            space.visibilityPriority == NSTouchBarItemPriorityNormal;

        Delegate *delegate = [[[Delegate alloc] init] autorelease];
        NSTouchBar *live = [[[NSTouchBar alloc] init] autorelease];
        NSCustomTouchBarItem *item = [[[NSCustomTouchBarItem alloc] initWithIdentifier:@"item"] autorelease];
        item.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 40, 30)] autorelease];
        item.customizationLabel = @"Item";
        item.visibilityPriority = NSTouchBarItemPriorityLow;
        live.defaultItemIdentifiers = @[@"item", @"made", NSTouchBarItemIdentifierOtherItemsProxy];
        live.templateItems = [NSSet setWithObject:item];
        live.customizationIdentifier = @"fixture.bar";
        live.delegate = delegate;
        NSTouchBar *copy = roundTrip(live, NO);
        copy.delegate = delegate;
        NSCustomTouchBarItem *copiedItem = [copy itemForIdentifier:@"item"];
        BOOL roundTripped = [copy.defaultItemIdentifiers isEqual:live.defaultItemIdentifiers] &&
            [copy.customizationIdentifier isEqual:@"fixture.bar"] && copy.templateItems.count == 1 &&
            [copiedItem.identifier isEqual:@"item"] && [copiedItem.customizationLabel isEqual:@"Item"] &&
            copiedItem.visibilityPriority == NSTouchBarItemPriorityLow &&
            NSEqualRects(copiedItem.view.frame, NSMakeRect(0, 0, 40, 30)) &&
            [[copy itemForIdentifier:@"made"] isKindOfClass:[NSCustomTouchBarItem class]];

        printf("NSTouchBar coding: nibBar=%d nibItems=%d roundTripped=%d\n", nibBar, nibItems, roundTripped);
        return nibBar && nibItems && roundTripped ? 0 : 2;
    }
}
