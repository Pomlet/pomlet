#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static BOOL EqualScalar(CGFloat a, CGFloat b) {
    return a == b || (isnan(a) && isnan(b));
}

static void CheckInsets(NSEdgeInsets actual, NSEdgeInsets expected) {
    assert(EqualScalar(actual.top, expected.top));
    assert(EqualScalar(actual.left, expected.left));
    assert(EqualScalar(actual.bottom, expected.bottom));
    assert(EqualScalar(actual.right, expected.right));
}

static void CheckDefaults(NSImage *image) {
    assert(image != nil);
    assert(image.resizingMode == NSImageResizingModeStretch);
    CheckInsets(image.capInsets, NSEdgeInsetsMake(0, 0, 0, 0));
}

int main(void) {
    @autoreleasepool {
        if (![NSImage instancesRespondToSelector:@selector(setResizingMode:)] ||
            ![NSImage instancesRespondToSelector:@selector(resizingMode)] ||
            ![NSImage instancesRespondToSelector:@selector(setCapInsets:)] ||
            ![NSImage instancesRespondToSelector:@selector(capInsets)]) {
            fprintf(stderr, "FAIL: NSImage resizing metadata API absent\n");
            return 21;
        }

#if TARGET_ABI_USES_IOS_VALUES
        assert(NSImageResizingModeTile == 0);
        assert(NSImageResizingModeStretch == 1);
#else
        assert(NSImageResizingModeStretch == 0);
        assert(NSImageResizingModeTile == 1);
#endif
        assert(sizeof(NSImageResizingMode) == sizeof(NSInteger));

        NSImage *empty = [[NSImage alloc] init];
        CheckDefaults(empty);
        [empty release];

        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(13, 7)];
        CheckDefaults(image);

        NSInteger modes[] = {-1, 0, 1, 2, 7, NSIntegerMax};
        for (NSUInteger i = 0; i < sizeof(modes) / sizeof(modes[0]); ++i) {
            image.resizingMode = (NSImageResizingMode)modes[i];
            assert((NSInteger)image.resizingMode == modes[i]);
        }

        NSEdgeInsets insets[] = {
            {0, 0, 0, 0},
            {1.25, 2.5, 3.75, 4.5},
            {100, 200, 300, 400},
            {-1, -2, -3, -4},
            {NAN, INFINITY, -INFINITY, 0},
        };
        for (NSUInteger i = 0; i < sizeof(insets) / sizeof(insets[0]); ++i) {
            image.capInsets = insets[i];
            CheckInsets(image.capInsets, insets[i]);
            assert(NSEqualSizes(image.size, NSMakeSize(13, 7)));
        }

        image.resizingMode = NSImageResizingModeTile;
        image.capInsets = NSEdgeInsetsMake(1, 2, 3, 4);
        NSImage *copy = [image copy];
        assert(copy != image);
        assert(copy.resizingMode == NSImageResizingModeTile);
        CheckInsets(copy.capInsets, NSEdgeInsetsMake(1, 2, 3, 4));
        assert(NSEqualSizes(copy.size, NSMakeSize(13, 7)));

        image.resizingMode = NSImageResizingModeStretch;
        image.capInsets = NSEdgeInsetsMake(0, 0, 0, 0);
        image.size = NSMakeSize(2, 2);
        assert(copy.resizingMode == NSImageResizingModeTile);
        CheckInsets(copy.capInsets, NSEdgeInsetsMake(1, 2, 3, 4));
        assert(NSEqualSizes(copy.size, NSMakeSize(13, 7)));

        [copy release];
        [image release];
        puts("PASS: NSImage resizing metadata defaults, raw values, size and copy isolation");
    }
    return 0;
}
