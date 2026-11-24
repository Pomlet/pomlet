#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

@interface FlippedBaselineContainer : NSView
@end
@implementation FlippedBaselineContainer
- (BOOL)isFlipped { return YES; }
@end

@interface OffsetBaselineView : NSView
@property(nonatomic) CGFloat topOffset;
@property(nonatomic) CGFloat bottomOffset;
@end
@implementation OffsetBaselineView
- (CGFloat)firstBaselineOffsetFromTop { return _topOffset; }
- (CGFloat)lastBaselineOffsetFromBottom { return _bottomOffset; }
- (void)setTopOffset:(CGFloat)value { _topOffset = value; [self invalidateIntrinsicContentSize]; }
- (void)setBottomOffset:(CGFloat)value { _bottomOffset = value; [self invalidateIntrinsicContentSize]; }
@end

static void equal(CGFloat actual, CGFloat expected) {
    if (fabs((double)actual - (double)expected) >= 0.00001) {
        printf("BASELINE ANCHORS mismatch actual=%.8f expected=%.8f\n", actual, expected);
        fflush(stdout);
    }
    assert(fabs((double)actual - (double)expected) < 0.00001);
}

static void custom(BOOL flipped) {
    NSView *parent = [[flipped ? [FlippedBaselineContainer class] : [NSView class] alloc]
        initWithFrame:NSMakeRect(0, 0, 300, 200)];
    OffsetBaselineView *first = [[OffsetBaselineView alloc] initWithFrame:NSMakeRect(0, 70, 100, 40)];
    OffsetBaselineView *second = [[OffsetBaselineView alloc] initWithFrame:NSMakeRect(150, 20, 100, 40)];
    first.topOffset = 12; first.bottomOffset = 7;
    second.topOffset = 27; second.bottomOffset = 11;
    second.translatesAutoresizingMaskIntoConstraints = NO;
    [parent addSubview:first];
    [parent addSubview:second];
    [NSLayoutConstraint activateConstraints:@[
        [second.widthAnchor constraintEqualToConstant:100],
        [second.heightAnchor constraintEqualToConstant:40],
        [second.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:150]
    ]];
    equal(first.baselineOffsetFromBottom, 0);
    equal(first.lastBaselineOffsetFromBottom, 7);

    NSLayoutConstraint *baseline = [second.firstBaselineAnchor constraintEqualToAnchor:first.firstBaselineAnchor];
    assert(baseline.firstItem == second && baseline.secondItem == first);
    assert(baseline.firstAttribute == NSLayoutAttributeFirstBaseline && baseline.secondAttribute == NSLayoutAttributeFirstBaseline);
    baseline.active = YES;
    [parent layoutSubtreeIfNeeded];
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -15 : 15);
    baseline.active = NO;

    baseline = [second.firstBaselineAnchor constraintEqualToAnchor:first.firstBaselineAnchor constant:5];
    baseline.active = YES;
    [parent layoutSubtreeIfNeeded];
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -10 : 10);
    first.topOffset = 17;
    [parent layoutSubtreeIfNeeded];
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -5 : 5);
    baseline.active = NO;

    baseline = [second.lastBaselineAnchor constraintEqualToAnchor:first.lastBaselineAnchor];
    assert(baseline.firstAttribute == NSLayoutAttributeLastBaseline);
    baseline.active = YES;
    [parent layoutSubtreeIfNeeded];
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? 4 : -4);
    baseline.active = NO;

    NSLayoutConstraint *top = [second.topAnchor constraintEqualToAnchor:parent.topAnchor];
    top.active = YES;
    baseline = [second.firstBaselineAnchor constraintEqualToAnchor:first.firstBaselineAnchor];
    baseline.priority = 250;
    baseline.active = YES;
    [parent layoutSubtreeIfNeeded];
    equal(second.frame.origin.y, flipped ? 0 : 160);
    baseline.priority = 1000;
    top.priority = 250;
    [parent setNeedsLayout:YES];
    [parent layoutSubtreeIfNeeded];
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -10 : 10);
    printf("BASELINE ANCHORS custom flipped=%d PASS constant changed-offset priority legacy\n", flipped);

    [first release];
    [second release];
    [parent release];
}

static CGFloat drawBaseline(NSTextField *field) {
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:field.attributedStringValue];
    NSLayoutManager *manager = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:field.bounds.size];
    container.lineFragmentPadding = 0;
    [manager addTextContainer:container];
    [storage addLayoutManager:manager];
    NSRange glyphs = [manager glyphRangeForTextContainer:container];
    assert(glyphs.length > 0);
    CGFloat position = [manager locationForGlyphAtIndex:glyphs.location].y;
    [container release];
    [manager release];
    [storage release];
    return position;
}

static void textFields(BOOL flipped) {
    NSView *parent = [[flipped ? [FlippedBaselineContainer class] : [NSView class] alloc]
        initWithFrame:NSMakeRect(0, 0, 300, 200)];
    NSTextField *first = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 70, 100, 40)];
    NSTextField *second = [[NSTextField alloc] initWithFrame:NSMakeRect(150, 20, 100, 40)];
    first.bordered = second.bordered = NO;
    first.bezeled = second.bezeled = NO;
    first.stringValue = second.stringValue = @"Baseline";
    first.font = [NSFont fontWithName:@"Helvetica" size:12];
    second.font = [NSFont fontWithName:@"Helvetica" size:24];
    second.translatesAutoresizingMaskIntoConstraints = NO;
    [parent addSubview:first];
    [parent addSubview:second];
    [NSLayoutConstraint activateConstraints:@[
        [second.widthAnchor constraintEqualToConstant:100],
        [second.heightAnchor constraintEqualToConstant:40],
        [second.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:150],
        [second.firstBaselineAnchor constraintEqualToAnchor:first.firstBaselineAnchor]
    ]];
    [parent layoutSubtreeIfNeeded];
    CGFloat old = first.firstBaselineOffsetFromTop;
    equal(old, drawBaseline(first));
    equal(second.firstBaselineOffsetFromTop, drawBaseline(second));
    CGFloat difference = second.firstBaselineOffsetFromTop-first.firstBaselineOffsetFromTop;
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -difference : difference);

    NSAttributedString *value = [[NSAttributedString alloc] initWithString:@"Baseline"
        attributes:@{NSFontAttributeName:[NSFont fontWithName:@"Helvetica" size:24]}];
    first.attributedStringValue = value;
    [value release];
    [parent layoutSubtreeIfNeeded];
    equal(first.font.pointSize, 12);
    assert(first.firstBaselineOffsetFromTop > old);
    equal(first.firstBaselineOffsetFromTop, drawBaseline(first));
    equal(second.frame.origin.y-first.frame.origin.y, 0);

    second.font = [NSFont fontWithName:@"Helvetica" size:12];
    [parent layoutSubtreeIfNeeded];
    difference = second.firstBaselineOffsetFromTop-first.firstBaselineOffsetFromTop;
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -difference : difference);
    equal(first.baselineOffsetFromBottom, first.lastBaselineOffsetFromBottom);
    first.bezeled = YES;
    [parent layoutSubtreeIfNeeded];
    difference = second.firstBaselineOffsetFromTop-first.firstBaselineOffsetFromTop;
    equal(second.frame.origin.y-first.frame.origin.y, flipped ? -difference : difference);
    first.stringValue = @"";
    assert(isfinite(first.firstBaselineOffsetFromTop));
    printf("BASELINE ANCHORS text flipped=%d PASS actual-glyph attributed-font font-change style empty\n", flipped);

    [first release];
    [second release];
    [parent release];
}

int main(void) {
    @autoreleasepool {
        printf("BASELINE ANCHORS ENTER\n");
        fflush(stdout);
        NSView *plain = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 40)];
        if (![plain respondsToSelector:@selector(firstBaselineAnchor)]) {
            printf("BASELINE ANCHORS FAIL missing firstBaselineAnchor\n");
            [plain release];
            return 1;
        }
        equal(plain.firstBaselineOffsetFromTop, 0);
        equal(plain.lastBaselineOffsetFromBottom, 0);
        equal(plain.baselineOffsetFromBottom, 0);
        [plain release];
        custom(NO);
        custom(YES);
        textFields(NO);
        textFields(YES);
        printf("BASELINE ANCHORS PASS public baseline constraints actual text layout no windows\n");
    }
    return 0;
}
