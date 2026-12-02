#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static void checkPanel(BOOL open)
{
    double start = [NSDate timeIntervalSinceReferenceDate];
    NSSavePanel *panel = open ? [NSOpenPanel openPanel] : [NSSavePanel savePanel];
    printf("%s PANEL CONSTRUCTED seconds=%.6f\n", open ? "OPEN" : "SAVE",
           [NSDate timeIntervalSinceReferenceDate] - start);
    assert(panel != nil);
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    panel.nameFieldStringValue = @"pomlet-save-panel-proof.docx";
    panel.allowedFileTypes = @[@"docx"];
    assert([panel.directoryURL isFileURL]);
    assert([panel.nameFieldStringValue isEqualToString:@"pomlet-save-panel-proof.docx"]);
    assert([panel.allowedFileTypes isEqualToArray:@[@"docx"]]);
    [panel close];
}

int main(void)
{
    setbuf(stdout, NULL);
    @autoreleasepool {
        [NSApplication sharedApplication];
        checkPanel(NO);
        checkPanel(YES);
        puts("FILE PANEL CONFIGURATION PASS save+open");
    }
}
