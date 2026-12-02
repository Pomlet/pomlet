#import <AppKit/AppKit.h>
#ifdef POMLET_PRIVATE_QUERY
#import "NSViewFittingSize.h"
#endif
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

@interface SizingButton : NSButton
@property unsigned invalidations;
@end

@implementation SizingButton
- (void)invalidateIntrinsicContentSize {
    ++_invalidations;
    [super invalidateIntrinsicContentSize];
}
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(21);
    }
}

static void check(NSButton *button, const char *phase) {
    NSRect frame = button.frame;
    NSRect bounds = button.bounds;
    NSSize cell = [button.cell cellSize];
    NSSize intrinsic = button.intrinsicContentSize;
    printf("BUTTON phase=%s cell=%g,%g intrinsic=%g,%g\n", phase,
            cell.width, cell.height, intrinsic.width, intrinsic.height);
    fflush(stdout);
    require(isfinite(intrinsic.width) && isfinite(intrinsic.height), "finite intrinsic size");
    require(intrinsic.width >= 0 && intrinsic.height >= 0, "nonnegative intrinsic size");
    // The cell measures the frame; the intrinsic size is its alignment rectangle (macOS 10.14.4 insets,
    // appkit-push-button-alignment-insets.m). Exact font and chrome values are not asserted here.
    NSEdgeInsets insets = button.alignmentRectInsets;
    require(NSEqualSizes(intrinsic, NSMakeSize(MAX(cell.width - insets.left - insets.right, 0),
            MAX(cell.height - insets.top - insets.bottom, 0))), "standard button intrinsic matches cell metrics");
#ifdef POMLET_PRIVATE_QUERY
    NSError *error = nil;
    NSSize fitting;
    require(NSViewCalculateFittingSize(button, &fitting, &error), "private fitting query succeeds");
    require(NSEqualSizes(fitting, intrinsic), "private fitting observes button intrinsic size");
#endif
    require(NSEqualRects(button.frame, frame), "query preserves frame");
    require(NSEqualRects(button.bounds, bounds), "query preserves bounds");
}

static void checkCases(NSImage *image) {
    for (unsigned bordered = 0; bordered != 2; ++bordered) {
        for (unsigned control = 0; control != 3; ++control) {
            for (unsigned kind = 0; kind != 6; ++kind) {
                NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(3, 4, 80, 24)];
                button.translatesAutoresizingMaskIntoConstraints = NO;
                button.bezelStyle = NSBezelStyleRounded;
                button.bordered = bordered;
                button.controlSize = control;
                button.title = kind == 0 ? @"" : @"Hello";
                if (kind == 2 || kind == 3) {
                    button.image = image;
                    button.imagePosition = kind == 2 ? NSImageLeft : NSImageOnly;
                }
                if (kind == 4 || kind == 5) {
                    button.alternateTitle = @"Much longer alternative";
                    [button setButtonType:NSButtonTypeToggle];
                    button.state = kind == 4 ? NSControlStateValueOff : NSControlStateValueOn;
                }
                check(button, "matrix");
                [button release];
            }
        }
    }
}

static void checkMutations(NSImage *image) {
    NSView *parent = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    SizingButton *button = [[SizingButton alloc] initWithFrame:NSMakeRect(3, 4, 80, 24)];
    [parent addSubview:button];
    button.title = @"Hello";

#define MUTATE(name, action) do { \
    button.invalidations = 0; \
    action; \
    /* Invalidation leaves -needsLayout alone (macOS 10.14.4/26.7.3, appkit-view-invalidate-intrinsic-size.m). */ \
    require(button.invalidations > 0, "changed geometry input invalidates intrinsic size"); \
    check(button, name); \
} while (0)

    MUTATE("title", button.title = @"A wider button title");
    MUTATE("font", button.font = [NSFont systemFontOfSize:20]);
    MUTATE("control-size", button.controlSize = NSControlSizeSmall);
    MUTATE("image", button.image = image);
    MUTATE("image-position", button.imagePosition = NSImageLeft);
    MUTATE("bordered", button.bordered = NO);
    MUTATE("alternate-title", button.alternateTitle = @"Alternative title");
    MUTATE("alternate-image", button.alternateImage = image);
    MUTATE("attributed-title", button.attributedTitle =
            [[[NSAttributedString alloc] initWithString:@"Styled title"] autorelease]);
    MUTATE("attributed-alternate", button.attributedAlternateTitle =
            [[[NSAttributedString alloc] initWithString:@"Styled alternative"] autorelease]);
    MUTATE("button-type", [button setButtonType:NSButtonTypeSwitch]);
#undef MUTATE

    [button release];
    [parent release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(17, 11)];
        checkCases(image);
        checkMutations(image);
        [image release];

        NSControl *control = [[NSControl alloc] initWithFrame:NSZeroRect];
        require(NSEqualSizes(control.intrinsicContentSize, NSMakeSize(-1, -1)),
                "generic control does not inherit button-specific metrics");
        [control release];
        NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect];
        check(popup, "popup-subclass");
        [popup release];
        puts("ButtonSizing PASS");
    }
    return 0;
}
