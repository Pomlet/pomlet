#import <AppKit/AppKit.h>
#ifdef ORIEL_PRIVATE_QUERY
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

// Native NSButton does not obtain intrinsic geometry through these public
// virtual cell sizing methods. Preserve that distinction for custom Office cells.
@interface OverrideButtonCell : NSButtonCell
@end
@implementation OverrideButtonCell
- (NSSize)cellSize { return NSMakeSize(1111, 2222); }
- (NSSize)cellSizeForBounds:(NSRect)bounds { return NSMakeSize(3333, 4444); }
@end
@interface OverrideButton : NSButton
@end
@implementation OverrideButton
+ (Class)cellClass { return [OverrideButtonCell class]; }
@end

@interface OverridePopupCell : NSPopUpButtonCell
@end
@implementation OverridePopupCell
- (NSSize)cellSize { return NSMakeSize(5555, 6666); }
@end
@interface OverridePopup : NSPopUpButton
@end
@implementation OverridePopup
+ (Class)cellClass { return [OverridePopupCell class]; }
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
    NSSize cell = button.cell.cellSize;
    NSSize intrinsic = button.intrinsicContentSize;
    printf("BUTTON phase=%s cell=%g,%g intrinsic=%g,%g\n", phase,
            cell.width, cell.height, intrinsic.width, intrinsic.height);
    fflush(stdout);
    require(isfinite(intrinsic.width) && isfinite(intrinsic.height), "finite intrinsic size");
    require(intrinsic.width >= 0 && intrinsic.height >= 0, "nonnegative intrinsic size");
    // Standard NSButton cells agree with their own natural metrics. Exact font
    // and chrome values differ across platforms and are not asserted here.
    require(NSEqualSizes(intrinsic, cell), "standard button intrinsic matches cell metrics");
#ifdef ORIEL_PRIVATE_QUERY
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
    button.needsLayout = NO; \
    parent.needsLayout = NO; \
    action; \
    require(button.invalidations > 0, "changed geometry input invalidates intrinsic size"); \
    require(button.needsLayout && parent.needsLayout, "mutation dirties button and parent"); \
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

static void checkCustomCells(void) {
    for (unsigned popup = 0; popup != 2; ++popup) {
        NSButton *base = [[(popup ? [NSPopUpButton class] : [NSButton class]) alloc] initWithFrame:NSZeroRect];
        NSButton *custom = [[(popup ? [OverridePopup class] : [OverrideButton class]) alloc] initWithFrame:NSZeroRect];
        NSSize expected = base.intrinsicContentSize;
        NSSize actual = custom.intrinsicContentSize;
        require(!NSEqualSizes(custom.cell.cellSize, expected), "public custom cell sizing remains overridden");
        require(NSEqualSizes(actual, expected), "custom public cell sizing does not replace intrinsic metrics");
#ifdef ORIEL_PRIVATE_QUERY
        NSSize fit;
        require(NSViewCalculateFittingSize(custom, &fit, NULL), "custom cell fitting succeeds");
        require(NSEqualSizes(fit, expected), "custom cell fitting uses independent intrinsic metrics");
#endif
        [custom release];
        [base release];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(17, 11)];
        checkCases(image);
        checkMutations(image);
        checkCustomCells();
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
