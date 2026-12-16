#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface NSObject (FormatControlFixture)
+ (id)importedTypeWithIdentifier:(NSString *)identifier;
- (NSString *)identifier;
- (NSString *)localizedDescription;
@end

@interface FormatNames : NSObject <NSOpenSavePanelDelegate>
@property BOOL duplicate;
@property BOOL replaceOnce;
@end
@implementation FormatNames
- (NSString *)panel:(id)panel displayNameForType:(id)type
{
    if (_replaceOnce) {
        _replaceOnce = NO;
        [panel setAllowedContentTypes:@[type]];
    }
    if (_duplicate)
        return @"Export format";
    return [[type identifier] isEqualToString:@"public.plain-text"] ? @"Plain text export" : nil;
}
@end

// The panel may hold other pop-up buttons (a path menu); the format control is the one that
// showsContentTypes brings on screen.
static void collectVisiblePopUps(NSView *view, NSMutableArray *popups)
{
    for (NSView *child in view.subviews) {
        if (child.hidden)
            continue;
        if ([child isKindOfClass:[NSPopUpButton class]])
            [popups addObject:child];
        collectVisiblePopUps(child, popups);
    }
}

static NSArray *visiblePopUps(NSView *view)
{
    NSMutableArray *popups = [NSMutableArray array];
    collectVisiblePopUps(view, popups);
    return popups;
}

static NSPopUpButton *shownFormatControl(NSArray *before, NSView *view)
{
    NSPopUpButton *found = nil;
    for (NSPopUpButton *popup in visiblePopUps(view)) {
        if ([before containsObject:popup])
            continue;
        assert(found == nil);
        found = popup;
    }
    return found;
}

static void chooseNextFormat(NSPopUpButton *popup)
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.1];
    while ([deadline timeIntervalSinceNow] > 0) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline
            inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event != nil)
            [NSApp sendEvent:event];
    }
    // Exercise the popup's tracking loop, selection and target/action dispatch.
    for (NSString *key in @[@"\r", [NSString stringWithFormat:@"%C", NSDownArrowFunctionKey]]) {
        NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:popup.window.windowNumber context:nil
            characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:0];
        [NSApp postEvent:event atStart:YES];
    }
    NSPoint point = [popup convertPoint:NSMakePoint(NSMidX(popup.bounds), NSMidY(popup.bounds)) toView:nil];
    NSEvent *click = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:point
        modifierFlags:0 timestamp:0 windowNumber:popup.window.windowNumber context:nil
        eventNumber:1 clickCount:1 pressure:1];
    [NSApp postEvent:click atStart:YES];
    NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast]
        inMode:NSDefaultRunLoopMode dequeue:YES];
    assert(event == click);
    [NSApp sendEvent:event];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        [[NSBundle bundleWithPath:@"/System/Library/Frameworks/UniformTypeIdentifiers.framework"] load];
        Class types = NSClassFromString(@"UTType");
        id word = [types importedTypeWithIdentifier:@"org.openxmlformats.wordprocessingml.document"];
        id text = [types importedTypeWithIdentifier:@"public.plain-text"];
        NSSavePanel *panel = [NSSavePanel savePanel];
        [panel setReleasedWhenClosed:NO];
        assert(!panel.showsContentTypes);
        panel.allowedContentTypes = @[word, text];
        NSArray *before = visiblePopUps(panel.contentView);
        panel.showsContentTypes = YES;
        NSPopUpButton *popup = shownFormatControl(before, panel.contentView);
        assert(popup != nil && !popup.hidden && popup.numberOfItems == 2);
        [popup.menu update];
        for (NSMenuItem *item in popup.itemArray)
            assert(item.enabled);
        assert([popup.itemTitles[0] isEqualToString:[word localizedDescription]]);
        assert([popup.selectedItem.representedObject isEqual:word]);
        NSRect initial = popup.frame;
        panel.nameFieldStringValue = @"draft.docx";
        [popup selectItemAtIndex:1];
        assert([popup sendAction:popup.action to:popup.target]);
        assert([[panel.currentContentType identifier] isEqualToString:@"public.plain-text"]);
        assert([panel.nameFieldStringValue isEqualToString:@"draft.txt"]);
        panel.currentContentType = word;
        assert([popup.selectedItem.representedObject isEqual:word]);

        FormatNames *names = [[FormatNames alloc] init];
        panel.delegate = names;
        assert([popup.itemTitles[0] isEqualToString:[word localizedDescription]]);
        assert([popup.itemTitles[1] isEqualToString:@"Plain text export"]);
        names.duplicate = YES;
        panel.allowedContentTypes = @[text, word];
        assert(popup.numberOfItems == 2 && popup.indexOfSelectedItem == 1);
        assert([popup.itemTitles[0] isEqualToString:@"Export format"]);
        assert([popup.itemTitles[1] isEqualToString:@"Export format"]);
        names.replaceOnce = YES;
        panel.allowedContentTypes = @[word, text];
        assert(panel.allowedContentTypes.count == 1 && popup.numberOfItems == 1);
        assert([popup.selectedItem.representedObject isEqual:word]);
        panel.delegate = nil;
        [names release];
        panel.allowedContentTypes = @[text, word];
        panel.currentContentType = nil;
        assert(popup.indexOfSelectedItem == 0);
        for (NSUInteger i = 0; i < 3; ++i) {
            panel.showsContentTypes = NO;
            assert(popup.hidden);
            panel.showsContentTypes = YES;
            assert(!popup.hidden && NSEqualRects(popup.frame, initial));
        }
        panel.allowedContentTypes = @[];
        assert(popup.hidden && panel.showsContentTypes);
        id unknown = [types importedTypeWithIdentifier:@"org.pomlet.unnamed-format"];
        assert([unknown localizedDescription] == nil);
        panel.allowedContentTypes = @[unknown];
        assert([popup.itemTitles[0] isEqualToString:@"org.pomlet.unnamed-format"]);
        panel.allowedContentTypes = @[word, text];
        assert(!popup.hidden && popup.numberOfItems == 2);
        NSSize size = panel.contentView.bounds.size;
        [panel setContentSize:NSMakeSize(size.width + 80, size.height + 40)];
        assert(popup.frame.size.width == initial.size.width + 80);
        assert(popup.frame.origin.y == initial.origin.y);

        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert([[NSFileManager defaultManager] createDirectoryAtPath:root
            withIntermediateDirectories:NO attributes:nil error:NULL]);
        panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
        panel.nameFieldStringValue = @"export.docx";
        __block BOOL completed = NO;
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK);
            completed = YES;
        }];
        chooseNextFormat(popup);
        [panel ok:nil];
        assert(completed && [panel.URL.lastPathComponent isEqualToString:@"export.txt"]);
        assert([@"format control" writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert([[NSString stringWithContentsOfURL:panel.URL encoding:NSUTF8StringEncoding error:NULL]
            isEqualToString:@"format control"]);
        assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
        [panel close];

        NSOpenPanel *open = [NSOpenPanel openPanel];
        open.allowedContentTypes = @[word, text];
        before = visiblePopUps(open.contentView);
        ((NSSavePanel *)open).showsContentTypes = YES;
        assert(shownFormatControl(before, open.contentView) == nil);
        [open close];
        puts("SAVE PANEL FORMAT CONTROL PASS visibility+labels+selection+duplicates+live-types+resize+write-reopen+open");
    }
}
