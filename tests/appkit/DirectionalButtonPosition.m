#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static void check(NSButton *button, NSCellImagePosition directional,
                  NSCellImagePosition physical) {
    button.imagePosition = physical;
    NSSize expected = button.intrinsicContentSize;
    button.imagePosition = directional;
    NSSize actual = button.intrinsicContentSize;
    printf("position=%lu size=%g,%g expected=%g,%g\n", (unsigned long)directional,
           actual.width, actual.height, expected.width, expected.height);
    fflush(stdout);
    assert(actual.width > 4 && actual.height > 0);
    assert(NSEqualSizes(actual, expected));
    assert(NSEqualSizes([button.cell cellSize], expected));
    [button sizeToFit];
    assert(NSEqualSizes(button.frame.size, expected));
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(12, 10)];
    for (unsigned bordered = 0; bordered < 2; ++bordered) {
        for (unsigned withImage = 0; withImage < 2; ++withImage) {
            for (unsigned rtl = 0; rtl < 2; ++rtl) {
                NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
                button.title = @"Skip to read-only mode";
                button.bordered = bordered;
                button.image = withImage ? image : nil;
                button.userInterfaceLayoutDirection = rtl
                    ? NSUserInterfaceLayoutDirectionRightToLeft
                    : NSUserInterfaceLayoutDirectionLeftToRight;
                check(button, NSImageLeading, rtl ? NSImageRight : NSImageLeft);
                check(button, NSImageTrailing, rtl ? NSImageLeft : NSImageRight);
                [button release];
            }
        }
    }
    [image release];
    puts("PASS directional button intrinsic size, cell size and sizeToFit");
} }
