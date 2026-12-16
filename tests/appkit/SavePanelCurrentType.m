#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface NSObject (CurrentTypeFixture)
+ (id)importedTypeWithIdentifier:(NSString *)identifier;
+ (id)typeWithFilenameExtension:(NSString *)extension;
- (NSString *)identifier;
@end

@interface FormatChangeDriver : NSObject
@property(assign) NSSavePanel *panel;
@property(assign) id type;
@property BOOL changeAllowed;
@property BOOL sent;
@property BOOL timedOut;
@property NSTimeInterval deadline;
@end
@implementation FormatChangeDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [timer invalidate];
    } else if (!_sent && NSApp.modalWindow != nil && NSApp.modalWindow != _panel) {
        _sent = YES;
        if (_changeAllowed)
            _panel.allowedContentTypes = @[_type];
        else
            _panel.currentContentType = _type;
    }
}
@end

static BOOL same(id type, NSString *identifier)
{
    return [[type identifier] isEqualToString:identifier];
}

static void checkSuspendedSave(NSString *root, id word, id text, BOOL changeAllowed)
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    panel.allowedContentTypes = @[word, text];
    panel.currentContentType = word;
    panel.nameFieldStringValue = @"existing.docx";
    __block NSUInteger calls = 0;
    [panel beginWithCompletionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK);
        ++calls;
    }];
    FormatChangeDriver *driver = [[FormatChangeDriver alloc] init];
    driver.panel = panel;
    driver.type = text;
    driver.changeAllowed = changeAllowed;
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 3;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    [panel ok:nil];
    [timer invalidate];
    assert(driver.sent && !driver.timedOut && calls == 0 && panel.visible);
    assert(panel.URL == nil && NSApp.modalWindow == nil);
    panel.nameFieldStringValue = @"after-format-change";
    [panel ok:nil];
    assert(calls == 1 && [panel.URL.lastPathComponent isEqualToString:@"after-format-change.txt"]);
    [driver release];
    [panel close];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        [[NSBundle bundleWithPath:@"/System/Library/Frameworks/UniformTypeIdentifiers.framework"] load];
        Class types = NSClassFromString(@"UTType");
        id word = [types importedTypeWithIdentifier:@"org.openxmlformats.wordprocessingml.document"];
        id text = [types importedTypeWithIdentifier:@"public.plain-text"];
        assert(word != nil && text != nil);
        id copied = [text copy];
        assert(copied != nil && [copied isEqual:text] && same(copied, @"public.plain-text"));
        [copied release];
        NSSavePanel *panel = [NSSavePanel savePanel];
        [panel setReleasedWhenClosed:NO];
        assert(panel.currentContentType == nil);
        panel.allowedContentTypes = @[word, text];
        assert(same(panel.currentContentType, [word identifier]));
        panel.nameFieldStringValue = @"draft.docx";
        panel.currentContentType = text;
        assert(same(panel.currentContentType, @"public.plain-text"));
        assert([panel.nameFieldStringValue isEqualToString:@"draft.txt"]);
        panel.currentContentType = nil;
        assert(same(panel.currentContentType, [word identifier]));
        assert([panel.nameFieldStringValue isEqualToString:@"draft.docx"]);
        panel.currentContentType = text;
        panel.allowedContentTypes = @[text, word];
        assert(same(panel.currentContentType, @"public.plain-text"));
        panel.allowedContentTypes = @[word];
        assert(same(panel.currentContentType, [word identifier]));
        panel.allowedContentTypes = @[];
        assert(panel.currentContentType == nil);
        panel.allowedFileTypes = @[@"txt"];
        assert(same(panel.currentContentType, @"public.plain-text"));
        // An undeclared imported type conforms to nothing even when given a supertype (see the QUIRK in
        // UTType.m), so the type outside the built-ins is the dynamic one of an unregistered extension.
        id data = [types importedTypeWithIdentifier:@"public.data"];
        id custom = [types typeWithFilenameExtension:@"pomlet-local-type"];
        panel.allowedContentTypes = @[custom];
        panel.currentContentType = custom;
        assert(same(panel.currentContentType, [custom identifier]));
        id item = [types importedTypeWithIdentifier:@"public.item"];
        @try { panel.currentContentType = item; assert(!"Invalid type accepted"); }
        @catch (NSException *exception) { assert([exception.name isEqualToString:NSInvalidArgumentException]); }

        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert([[NSFileManager defaultManager] createDirectoryAtPath:root
            withIntermediateDirectories:NO attributes:nil error:NULL]);
        panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
        panel.allowedContentTypes = @[word, text];
        panel.currentContentType = text;
        panel.nameFieldStringValue = @"selected";
        __block NSUInteger calls = 0;
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK);
            ++calls;
        }];
        [panel ok:nil];
        assert(calls == 1 && [panel.URL.lastPathComponent isEqualToString:@"selected.txt"]);
        assert([@"selected format" writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert([[NSString stringWithContentsOfURL:panel.URL encoding:NSUTF8StringEncoding error:NULL]
            isEqualToString:@"selected format"]);
        panel.allowedContentTypes = @[data];
        panel.currentContentType = data;
        panel.nameFieldStringValue = @"no-extension";
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK);
            ++calls;
        }];
        [panel ok:nil];
        assert(calls == 2 && [panel.URL.lastPathComponent isEqualToString:@"no-extension"]);
        panel.allowedContentTypes = @[];
        panel.currentContentType = text;
        assert(panel.currentContentType == nil);
        panel.currentContentType = nil;
        panel.nameFieldStringValue = @"reset-unrestricted";
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK);
            ++calls;
        }];
        [panel ok:nil];
        assert(calls == 3 && [panel.URL.lastPathComponent isEqualToString:@"reset-unrestricted"]);

        panel.allowedContentTypes = @[word];
        panel.currentContentType = text;
        panel.nameFieldStringValue = @"outside";
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel);
            ++calls;
        }];
        [panel ok:nil];
        assert(calls == 3 && panel.visible && panel.URL == nil);
        [panel cancel:nil];
        assert(calls == 4);
        assert([@"original" writeToFile:[root stringByAppendingPathComponent:@"existing.docx"]
            atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        checkSuspendedSave(root, word, text, NO);
        checkSuspendedSave(root, word, text, YES);
        assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
        [panel close];
        puts("SAVE PANEL CURRENT TYPE PASS default+selection+reset+legacy+live-types+validation+extension+write-reopen");
    }
}
