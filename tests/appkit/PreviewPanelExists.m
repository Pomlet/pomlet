#import <AppKit/AppKit.h>
#import <Quartz/Quartz.h>
#include <stdio.h>

// +[QLPreviewPanel sharedPreviewPanelExists] answers NO until the shared panel is created, and
// asking does not create it (as observed on macOS 27.2.1).
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        if ([QLPreviewPanel sharedPreviewPanelExists] || [QLPreviewPanel sharedPreviewPanelExists]) {
            fprintf(stderr, "PREVIEW PANEL FAIL a shared panel exists before one was requested\n");
            return 1;
        }

        puts("PREVIEW PANEL PASS");
    }
    return 0;
}
