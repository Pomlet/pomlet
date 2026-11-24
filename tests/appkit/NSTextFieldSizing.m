#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(21);
    }
}

static NSTextField *makeField(unsigned mode, BOOL background, unsigned kind, BOOL editable) {
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(3, 4, 100, 30)];
    field.stringValue = kind == 0 ? @"" : kind == 1 ? @"fixture" : @"fixture fixture";
    field.font = [NSFont systemFontOfSize:13];
    field.bezeled = NO;
    field.bordered = NO;
    if (mode == 1)
        field.bordered = YES;
    if (mode == 2)
        field.bezeled = YES;

    field.editable = editable;
    field.drawsBackground = background;
    return field;
}

static void checkSizing(unsigned mode, BOOL background, unsigned kind, BOOL editable) {
    NSTextField *field = makeField(mode, background, kind, editable);
    NSRect before = field.frame;
    NSSize natural = field.intrinsicContentSize;
    NSSize cell = field.cell.cellSize;
    NSRect alignment = [field alignmentRectForFrame:NSMakeRect(0, 0, cell.width, cell.height)];

    printf("FIELD mode=%u bg=%d kind=%u edit=%d cell=%g,%g natural=%g,%g",
            mode, background, kind, editable, cell.width, cell.height, natural.width, natural.height);
    require(natural.height > 0, "positive line height, including empty");
    require(editable ? natural.width == NSViewNoIntrinsicMetric :
            natural.width == ceil(alignment.size.width), "natural alignment width");
    if (kind != 0)
        require(natural.height == ceil(alignment.size.height), "natural alignment height");

    field.preferredMaxLayoutWidth = 20;
    NSSize wrapped = field.intrinsicContentSize;
    printf(" wrapped=%g,%g\n", wrapped.width, wrapped.height);
    fflush(stdout);

    if (editable) {
        require(wrapped.width == NSViewNoIntrinsicMetric, "editable has no intrinsic width");
        require(wrapped.height == natural.height, "editable natural height");
    } else {
        require(wrapped.width <= 20, "preferred alignment width");
        require(wrapped.height >= natural.height, "wrapped height lower bound");
        if (kind == 2)
            require(wrapped.height > natural.height, "wrapped multiline measurement");
    }

    require(NSEqualRects(before, field.frame), "query frame immutability");
    [field release];
}

static void checkNarrowWidth(unsigned mode) {
    NSTextField *field = makeField(mode, YES, 2, NO);
    NSRect before = field.frame;
    NSSize natural = field.intrinsicContentSize;
    field.preferredMaxLayoutWidth = 1;
    NSSize narrow = field.intrinsicContentSize;

    // A nonpositive text budget retains one line. Border chrome has a minimum width.
    require(narrow.width == (mode == 0 ? 1 : 4), "narrow plain/bordered width");
    require(narrow.height == natural.height, "nonpositive text budget retains natural height");
    require(NSEqualRects(before, field.frame), "narrow query frame immutability");
    printf("NARROW mode=%u intrinsic=%g,%g\n", mode, narrow.width, narrow.height);
    [field release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        unsigned count = 0;
        for (unsigned mode = 0; mode < 3; ++mode) {
            for (unsigned background = 0; background < 2; ++background) {
                for (unsigned kind = 0; kind < 3; ++kind) {
                    for (unsigned editable = 0; editable < 2; ++editable) {
                        checkSizing(mode, background, kind, editable);
                        ++count;
                    }
                }
            }
        }

        checkNarrowWidth(0);
        checkNarrowWidth(1);
        printf("PASS field sizing=%u narrow=2\n", count);
    }
    return 0;
}
