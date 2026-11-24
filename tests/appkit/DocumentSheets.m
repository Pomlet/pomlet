#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include "X11WindowPixels.h"

static NSUInteger destroyedTokens;
@interface SheetToken : NSObject
@end
@implementation SheetToken
- (void)dealloc { ++destroyedTokens; [super dealloc]; }
@end

@interface SheetInputView : NSView
@property NSUInteger keys;
@end
@implementation SheetInputView
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)event { ++_keys; }
@end

@interface LegacySheetDelegate : NSObject
@property NSUInteger calls;
@property NSModalResponse response;
@property void *context;
- (void)panelDidEnd:(NSSavePanel *)panel returnCode:(NSModalResponse)response contextInfo:(void *)context;
@end
@implementation LegacySheetDelegate
- (void)panelDidEnd:(NSSavePanel *)panel returnCode:(NSModalResponse)response contextInfo:(void *)context
{
    assert([NSThread isMainThread]);
    assert(panel.sheetParent == nil);
    ++_calls;
    _response = response;
    _context = context;
}
@end

@interface ClosingSheetObserver : NSObject
- (void)willBeginSheet:(NSNotification *)notification;
@end
@implementation ClosingSheetObserver
- (void)willBeginSheet:(NSNotification *)notification { [notification.object close]; }
@end

@interface SheetStopper : NSObject
@property(retain) NSWindow *sheet;
@property NSModalResponse response;
@property BOOL sent;
@property BOOL applicationModal;
@property BOOL timedOut;
@property double deadline;
- (void)tick:(NSTimer *)timer;
@end
@implementation SheetStopper
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [timer invalidate];
    } else if (!_sent && NSApp.modalWindow == _sheet) {
        _sent = YES;
        if (_applicationModal)
            [NSApp stopModalWithCode:_response];
        else
            [NSApp endSheet:_sheet returnCode:_response];
    }
}
- (void)dealloc { [_sheet release]; [super dealloc]; }
@end

static NSWindow *window(void)
{
    NSWindow *result = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    [result setReleasedWhenClosed:NO];
    return result;
}

static NSEvent *key(NSWindow *target)
{
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0
        timestamp:0 windowNumber:target.windowNumber context:nil characters:@"x"
        charactersIgnoringModifiers:@"x" isARepeat:NO keyCode:7];
}

static void checkTransient(NSWindow *sheet, NSWindow *parent)
{
    void *(*openDisplay)(const char *) = dlsym(RTLD_DEFAULT, "XOpenDisplay");
    int (*getTransient)(void *, unsigned long, unsigned long *) = dlsym(RTLD_DEFAULT, "XGetTransientForHint");
    int (*closeDisplay)(void *) = dlsym(RTLD_DEFAULT, "XCloseDisplay");
    assert(openDisplay && getTransient && closeDisplay);
    void *display = openDisplay(NULL);
    assert(display != NULL);
    unsigned long actual = 0;
    assert(getTransient(display, [[sheet platformWindow] windowHandle], &actual));
    assert(actual == [[parent platformWindow] windowHandle]);
    closeDisplay(display);
}

static NSTextField *nameField(NSView *view)
{
    if ([view isKindOfClass:[NSTextField class]] && [(NSTextField *)view isEditable])
        return (NSTextField *)view;
    for (NSView *child in view.subviews) {
        NSTextField *field = nameField(child);
        if (field != nil)
            return field;
    }
    return nil;
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *parent = window(), *other = window();
        [parent makeKeyAndOrderFront:nil];
        [other makeKeyAndOrderFront:nil];
        [other makeMainWindow];
        NSWindow *first = window(), *second = window();
        assert([parent respondsToSelector:@selector(beginSheet:completionHandler:)]);
        SheetInputView *parentInput = [[SheetInputView alloc] initWithFrame:parent.contentView.bounds];
        SheetInputView *otherInput = [[SheetInputView alloc] initWithFrame:other.contentView.bounds];
        [parent.contentView addSubview:parentInput];
        [other.contentView addSubview:otherInput];
        assert([parent makeFirstResponder:parentInput]);
        assert([other makeFirstResponder:otherInput]);
        __block NSUInteger callbacks = 0;
        NSModalResponse wide = ((NSModalResponse)1 << 40) + 73;
        @autoreleasepool {
            SheetToken *token = [[[SheetToken alloc] init] autorelease];
            [parent beginSheet:first completionHandler:^(NSModalResponse response) {
                assert([NSThread isMainThread] && response == wide);
                assert(first.sheetParent == nil);
                assert([token isKindOfClass:[SheetToken class]]);
                assert(callbacks == 0);
                ++callbacks;
            }];
            [second makeKeyAndOrderFront:nil];
            [parent beginSheet:second completionHandler:^(NSModalResponse response) {
                assert(response == NSModalResponseCancel && callbacks == 1);
                ++callbacks;
            }];
        }
        assert(destroyedTokens == 0 && callbacks == 0 && NSApp.modalWindow == nil);
        assert(parent.attachedSheet == first && first.sheetParent == parent && second.sheetParent == parent);
        assert(parent.sheets.count == 2 && first.visible && !second.visible && first.isSheet);
        checkTransient(first, parent);
        [parent sendEvent:key(parent)];
        [other sendEvent:key(other)];
        assert(parentInput.keys == 0 && otherInput.keys == 1);
        [NSApp endSheet:first returnCode:wide];
        assert(callbacks == 1 && parent.attachedSheet == second && second.visible && !first.visible);
        [parent endSheet:second returnCode:NSModalResponseCancel];
        assert(callbacks == 2 && parent.attachedSheet == nil && parent.sheets.count == 0);
        [parent endSheet:second]; // Repeated dismissal is harmless.
        [NSApp endSheet:first];
        [parent sendEvent:key(parent)];
        assert(parentInput.keys == 1);

        [parent beginSheet:first completionHandler:nil];
        __block BOOL pendingCancelled = NO;
        [parent beginSheet:second completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel);
            pendingCancelled = YES;
        }];
        [parent endSheet:second returnCode:NSModalResponseCancel];
        assert(pendingCancelled && parent.attachedSheet == first && parent.sheets.count == 1);
        [parent endSheet:first];
        assert(parent.attachedSheet == nil);

        NSWindow *third = window();
        __block NSUInteger sequence = 0;
        [parent beginSheet:first completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseStop && sequence++ == 0);
            [parent beginSheet:third completionHandler:^(NSModalResponse result) {
                assert(result == NSModalResponseStop && sequence++ == 2);
            }];
        }];
        [parent beginSheet:second completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseStop && sequence++ == 1);
        }];
        [parent endSheet:first];
        assert(parent.attachedSheet == second);
        [parent endSheet:second];
        assert(parent.attachedSheet == third);
        [parent endSheet:third];
        assert(sequence == 3 && parent.sheets.count == 0);
        [third close]; [third release];

        NSFileManager *manager = [NSFileManager defaultManager];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert([manager createDirectoryAtPath:root withIntermediateDirectories:NO attributes:nil error:NULL]);
        NSData *payload = [@"Document sheet round trip\n" dataUsingEncoding:NSUTF8StringEncoding];
        NSSavePanel *save = [NSSavePanel savePanel];
        [save setReleasedWhenClosed:NO];
        save.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
        save.nameFieldStringValue = @"suggested.txt";
        __block NSUInteger saveCallbacks = 0;
        [save beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK && save.sheetParent == nil);
            assert([save.URL.path isEqualToString:[root stringByAppendingPathComponent:@"sheet-entry.txt"]]);
            assert([payload writeToURL:save.URL options:NSDataWritingAtomic error:NULL]);
            assert([[NSData dataWithContentsOfURL:save.URL] isEqualToData:payload]);
            ++saveCallbacks;
        }];
        assert(parent.attachedSheet == save && saveCallbacks == 0 && NSApp.modalWindow == nil);
        NSTextField *field = nameField(save.contentView);
        assert(field != nil && [save makeFirstResponder:field]);
        [(id)field.currentEditor insertText:@"sheet-entry.txt"];
        [save performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
        assert(saveCallbacks == 1 && parent.attachedSheet == nil);

        NSOpenPanel *open = [NSOpenPanel openPanel];
        [open setReleasedWhenClosed:NO];
        open.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
        [open beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK && open.URLs.count == 1);
            assert([[NSData dataWithContentsOfURL:open.URLs[0]] isEqualToData:payload]);
            ++saveCallbacks;
        }];
        NSOutlineView *tree = nil;
        NSMutableArray *views = [NSMutableArray arrayWithObject:open.contentView];
        while (views.count != 0) {
            NSView *view = [[[views lastObject] retain] autorelease];
            [views removeLastObject];
            if ([view isKindOfClass:[NSOutlineView class]]) {
                tree = (NSOutlineView *)view;
                break;
            }
            [views addObjectsFromArray:view.subviews];
        }
        assert(tree != nil && tree.numberOfRows == 1);
        [tree selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [open performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
        assert(saveCallbacks == 2 && parent.attachedSheet == nil);
        [open beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel && open.URLs.count == 0);
            ++saveCallbacks;
        }];
        [open performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
        assert(saveCallbacks == 3 && parent.attachedSheet == nil);

        LegacySheetDelegate *legacy = [[LegacySheetDelegate alloc] init];
        int context = 1;
        [save beginSheetForDirectory:NSTemporaryDirectory() file:@"legacy.txt" modalForWindow:parent
            modalDelegate:legacy didEndSelector:@selector(panelDidEnd:returnCode:contextInfo:) contextInfo:&context];
        assert(parent.attachedSheet == save && legacy.calls == 0 && NSApp.modalWindow == nil);
        [save performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
        assert(legacy.calls == 1 && legacy.response == NSModalResponseCancel && legacy.context == &context);
        [open beginSheetForDirectory:root file:nil types:@[@"txt"] modalForWindow:parent
            modalDelegate:legacy didEndSelector:@selector(panelDidEnd:returnCode:contextInfo:) contextInfo:&context];
        assert(parent.attachedSheet == open && legacy.calls == 1);
        [open performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
        assert(legacy.calls == 2 && legacy.response == NSModalResponseCancel);
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        BOOL priorModalSetting = [defaults boolForKey:@"NSRunAllSheetsAsModalPanel"];
        [defaults setBool:YES forKey:@"NSRunAllSheetsAsModalPanel"];
        NSRect originalFrame = first.frame;
        NSUInteger originalStyle = first.styleMask;
        NSInteger originalLevel = first.level;
        SheetStopper *stopper = [[SheetStopper alloc] init];
        stopper.sheet = first;
        stopper.response = wide;
        stopper.deadline = [NSDate timeIntervalSinceReferenceDate] + 4;
        NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:stopper
            selector:@selector(tick:) userInfo:nil repeats:YES];
        [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
        [NSApp beginSheet:first modalForWindow:parent modalDelegate:legacy
            didEndSelector:@selector(panelDidEnd:returnCode:contextInfo:) contextInfo:&context];
        [timer invalidate];
        assert(stopper.sent && !stopper.timedOut && legacy.calls == 3 && legacy.response == wide);
        assert(NSApp.modalWindow == nil && !first.visible);
        assert(first.isSheet && first.styleMask == originalStyle && first.level == originalLevel);
        assert(NSEqualRects(first.frame, originalFrame));
        [stopper release];
        [parent beginSheet:first completionHandler:nil];
        assert(parent.attachedSheet == first && NSApp.modalWindow == nil);
        [parent endSheet:first];
        [defaults setBool:priorModalSetting forKey:@"NSRunAllSheetsAsModalPanel"];
        stopper = [[SheetStopper alloc] init];
        stopper.sheet = open;
        stopper.response = wide;
        stopper.applicationModal = YES;
        stopper.deadline = [NSDate timeIntervalSinceReferenceDate] + 4;
        timer = [NSTimer timerWithTimeInterval:0.01 target:stopper
            selector:@selector(tick:) userInfo:nil repeats:YES];
        [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSDefaultRunLoopMode];
        [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
        [open beginSheetForDirectory:root file:nil types:@[@"txt"] modalForWindow:nil
            modalDelegate:legacy didEndSelector:@selector(panelDidEnd:returnCode:contextInfo:) contextInfo:&context];
        while (legacy.calls < 4 && [NSDate timeIntervalSinceReferenceDate] < stopper.deadline + 1)
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        [timer invalidate];
        assert(stopper.sent && !stopper.timedOut && legacy.calls == 4 && legacy.response == wide);
        assert(NSApp.modalWindow == nil);
        [stopper release];
        [legacy release];
        assert([manager removeItemAtPath:root error:NULL]);

        __block NSUInteger closeCallbacks = 0;
        [parent beginSheet:first completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel);
            ++closeCallbacks;
        }];
        [parent beginSheet:second completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel);
            ++closeCallbacks;
        }];
        [parent close];
        assert(closeCallbacks == 2 && parent.sheets.count == 0 && !first.visible && !second.visible);
        __block NSWindow *closingOwner = window();
        [closingOwner makeKeyAndOrderFront:nil];
        ClosingSheetObserver *observer = [[ClosingSheetObserver alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:observer selector:@selector(willBeginSheet:)
            name:NSWindowWillBeginSheetNotification object:closingOwner];
        __block NSUInteger reentrantCancellation = 0;
        [closingOwner beginSheet:first completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel);
            [closingOwner release];
            closingOwner = nil;
            ++reentrantCancellation;
        }];
        [[NSNotificationCenter defaultCenter] removeObserver:observer];
        [observer release];
        assert(reentrantCancellation == 1 && closingOwner == nil && !first.visible && first.sheetParent == nil);
        [first close]; [first release];
        [second close]; [second release];
        [save close]; [open close];
        [parent close]; [other close];
        [parentInput release]; [otherInput release];
        [parent release]; [other release];
        puts("DOCUMENT SHEETS PASS queue+ownership+wide-response+parent-input+other-window+native-parent+save-reopen+open+legacy+modal-setting+parent-close");
    }
}
