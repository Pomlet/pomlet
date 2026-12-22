#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>

@interface StackMetricView : NSView
@property NSSize metric;
@property unsigned setters;
@end
@implementation StackMetricView
- (NSSize)intrinsicContentSize { return _metric; }
- (void)setFrame:(NSRect)value { ++_setters; [super setFrame:value]; }
- (void)setFrameSize:(NSSize)value { ++_setters; [super setFrameSize:value]; }
- (void)setFrameOrigin:(NSPoint)value { ++_setters; [super setFrameOrigin:value]; }
@end

typedef struct {
    NSInteger distribution;
    unsigned grouping, priorities;
    CGFloat width, fitWidth, fitHeight;
    NSUInteger rowCount;
} StackCase;

// Native unshown-window oracle: stack-layout/StackOracle.m, 90 cases.
static const StackCase cases[] = {
    {-1, 0, 0, 200, 88, 20, 16},
    {-1, 0, 1, 200, 88, 20, 16},
    {-1, 0, 1, 60, 88, 20, 16},
    {-1, 0, 2, 200, 88, 20, 16},
    {-1, 0, 2, 60, 88, 20, 16},
    {-1, 1, 0, 200, 88, 20, 16},
    {-1, 1, 1, 200, 88, 20, 16},
    {-1, 1, 1, 60, 88, 20, 16},
    {-1, 1, 2, 200, 88, 20, 16},
    {-1, 1, 2, 60, 88, 20, 16},
    {-1, 2, 0, 200, 88, 20, 17},
    {-1, 2, 1, 200, 88, 20, 17},
    {-1, 2, 1, 60, 88, 20, 17},
    {-1, 2, 2, 200, 88, 20, 17},
    {-1, 2, 2, 60, 88, 20, 17},
    {0, 0, 0, 200, 88, 20, 13},
    {0, 0, 1, 200, 88, 20, 13},
    {0, 0, 1, 60, 88, 20, 13},
    {0, 0, 2, 200, 88, 20, 13},
    {0, 0, 2, 60, 88, 20, 13},
    {0, 1, 0, 200, 88, 20, 13},
    {0, 1, 1, 200, 88, 20, 13},
    {0, 1, 1, 60, 88, 20, 13},
    {0, 1, 2, 200, 88, 20, 13},
    {0, 1, 2, 60, 88, 20, 13},
    {0, 2, 0, 200, 88, 20, 13},
    {0, 2, 1, 200, 88, 20, 13},
    {0, 2, 1, 60, 88, 20, 13},
    {0, 2, 2, 200, 88, 20, 13},
    {0, 2, 2, 60, 88, 20, 13},
    {1, 0, 0, 200, 108, 20, 15},
    {1, 0, 1, 200, 68, 20, 15},
    {1, 0, 1, 60, 68, 20, 15},
    {1, 0, 2, 200, 108, 20, 15},
    {1, 0, 2, 60, 108, 20, 15},
    {1, 1, 0, 200, 108, 20, 15},
    {1, 1, 1, 200, 68, 20, 15},
    {1, 1, 1, 60, 68, 20, 15},
    {1, 1, 2, 200, 108, 20, 15},
    {1, 1, 2, 60, 108, 20, 15},
    {1, 2, 0, 200, 108, 20, 15},
    {1, 2, 1, 200, 68, 20, 15},
    {1, 2, 1, 60, 68, 20, 15},
    {1, 2, 2, 200, 108, 20, 15},
    {1, 2, 2, 60, 108, 20, 15},
    {2, 0, 0, 200, 88, 20, 15},
    {2, 0, 1, 200, 88, 20, 15},
    {2, 0, 1, 60, 88, 20, 15},
    {2, 0, 2, 200, 88, 20, 15},
    {2, 0, 2, 60, 88, 20, 15},
    {2, 1, 0, 200, 88, 20, 15},
    {2, 1, 1, 200, 88, 20, 15},
    {2, 1, 1, 60, 88, 20, 15},
    {2, 1, 2, 200, 88, 20, 15},
    {2, 1, 2, 60, 88, 20, 15},
    {2, 2, 0, 200, 88, 20, 15},
    {2, 2, 1, 200, 88, 20, 15},
    {2, 2, 1, 60, 88, 20, 15},
    {2, 2, 2, 200, 88, 20, 15},
    {2, 2, 2, 60, 88, 20, 15},
    {3, 0, 0, 200, 88, 20, 17},
    {3, 0, 1, 200, 88, 20, 17},
    {3, 0, 1, 60, 88, 20, 17},
    {3, 0, 2, 200, 88, 20, 17},
    {3, 0, 2, 60, 88, 20, 17},
    {3, 1, 0, 200, 88, 20, 17},
    {3, 1, 1, 200, 88, 20, 17},
    {3, 1, 1, 60, 88, 20, 17},
    {3, 1, 2, 200, 88, 20, 17},
    {3, 1, 2, 60, 88, 20, 17},
    {3, 2, 0, 200, 88, 20, 17},
    {3, 2, 1, 200, 88, 20, 17},
    {3, 2, 1, 60, 88, 20, 17},
    {3, 2, 2, 200, 88, 20, 17},
    {3, 2, 2, 60, 88, 20, 17},
    {4, 0, 0, 200, 88, 20, 17},
    {4, 0, 1, 200, 88, 20, 17},
    {4, 0, 1, 60, 88, 20, 17},
    {4, 0, 2, 200, 88, 20, 17},
    {4, 0, 2, 60, 88, 20, 17},
    {4, 1, 0, 200, 88, 20, 17},
    {4, 1, 1, 200, 88, 20, 17},
    {4, 1, 1, 60, 88, 20, 17},
    {4, 1, 2, 200, 88, 20, 17},
    {4, 1, 2, 60, 88, 20, 17},
    {4, 2, 0, 200, 88, 20, 17},
    {4, 2, 1, 200, 88, 20, 17},
    {4, 2, 1, 60, 88, 20, 17},
    {4, 2, 2, 200, 88, 20, 17},
    {4, 2, 2, 60, 88, 20, 17},
};

static void require(BOOL condition, unsigned index, const char *name) {
    if (!condition) {
        fprintf(stderr, "FAIL stack case=%u %s\n", index, name);
        exit(1);
    }
}

static void actualPriorityControls(void) {
    const NSSize expected[] = {{50,88},{250,20},{210,20},{170,20},{140,20}};
    for (unsigned mode = 0; mode != 5; ++mode) {
        BOOL vertical = mode == 0;
        BOOL mixed = mode < 3;
        NSStackView *stack = [[NSStackView alloc] initWithFrame:NSMakeRect(0,0,300,200)];
        stack.orientation = vertical ? 1 : 0;
        stack.spacing = mode == 1 || mode == 3 ? 10 : 0;
        if (vertical) {
            [stack setHuggingPriority:1000 forOrientation:0];
            [stack setHuggingPriority:1000 forOrientation:1];
        } else {
            [stack setClippingResistancePriority:250 forOrientation:0];
        }
        NSMutableArray *children = [NSMutableArray array];
        for (unsigned index = 0; index != 4; ++index) {
            StackMetricView *view = [[StackMetricView alloc] initWithFrame:NSZeroRect];
            view.metric = NSMakeSize(50-10*index,20-3*index);
            [stack addView:view inGravity:mixed && index >= 2 ? (index == 2 ? 2 : 3) : 1];
            [children addObject:view];
            [view release];
        }
        for (StackMetricView *view in children) view.setters = 0;
        NSRect before = stack.frame;
        NSSize fit = stack.fittingSize;
        require(NSEqualSizes(fit,expected[mode]) &&
                stack.constraints.count == (vertical ? 14 : mixed ? 31 : 30),
                mode,"actual custom stack priority fitting and rows");
        require(NSEqualRects(before,stack.frame),mode,"custom priority root purity");
        for (StackMetricView *view in children)
            require(NSEqualRects(view.frame,NSZeroRect) && !view.setters,
                    mode,"custom priority child purity");
        NSUInteger centers = 0, aligns = 0, gaps = 0, inequalities = 0;
        NSUInteger terminalMinimum = 0, terminalPreference = 0;
        for (NSLayoutConstraint *row in stack.constraints) {
            require(row.active && row.multiplier == 1,mode,"custom priority active rows");
            if ([row.identifier isEqualToString:@"NSStackView.CenterGroup.Center"]) {
                ++centers;
                require(row.firstItem == [children objectAtIndex:2] && row.secondItem == stack &&
                        row.firstAttribute == (vertical ? 10 : 9) &&
                        row.secondAttribute == row.firstAttribute && row.relation == 0 &&
                        row.constant == 0 && row.priority == 260,
                        mode,"custom priority center group metadata");
            }
            if ([row.identifier isEqualToString:@"NSStackView.Align"]) ++aligns;
            if (row.relation != 0) ++inequalities;
            if ([row.identifier isEqualToString:@"NSStackView.Stack"]) {
                ++gaps;
                NSUInteger childIndex = [children indexOfObjectIdenticalTo:row.firstItem];
                float expectedPriority = vertical ? 1000 : mixed && childIndex >= 2 ?
                        nextafterf(250.0f,0.0f) : (float)(750.0-.01*(double)childIndex);
                require(childIndex > 0 && childIndex < 4 &&
                        row.secondItem == [children objectAtIndex:childIndex-1] &&
                        row.firstAttribute == (vertical ? 3 : 1) &&
                        row.secondAttribute == (vertical ? 4 : 2) && row.relation == 0 &&
                        row.constant == stack.spacing && row.priority == expectedPriority,
                        mode,"custom priority gap metadata");
            }
            if (!vertical && [row.identifier isEqualToString:@"NSStackView.Edge.Trailing"] &&
                    row.firstItem == stack && row.secondItem == [children lastObject]) {
                require(row.firstAttribute == 2 && row.secondAttribute == 2 && row.constant == 0,
                        mode,"custom priority terminal edge metadata");
                if (row.relation == 1 && row.priority == 250) ++terminalMinimum;
                if (row.relation == -1 && row.priority ==
                        (mixed ? 750 : nextafterf(250.0f,0.0f))) ++terminalPreference;
            }
        }
        require(centers == (mixed ? 1 : 0) && gaps == 3,mode,"custom priority row families");
        require(vertical ? (aligns == 0 && inequalities == 0) :
                (aligns == 4 && terminalMinimum == 1 && terminalPreference == 1),
                mode,"required hugging topology and clipping inequalities");
        [stack release];
    }
}

static void extraControls(void) {
    const NSSize expected[] = {{90,20},{100,20},{50,86},{50,120}};
    const NSUInteger rows[] = {16,16,30,31};
    for (unsigned index = 0; index != 4; ++index) {
        BOOL vertical = index >= 2;
        NSStackView *stack = [[NSStackView alloc] initWithFrame:NSMakeRect(0,0,300,200)];
        stack.orientation = vertical ? 1 : 0;
        stack.alignment = vertical ? 5 : 3;
        stack.spacing = vertical ? 8 : (index == 0 ? 0 : 10);
        NSMutableArray *children = [NSMutableArray array];
        for (unsigned child = 0; child < (vertical ? 4 : 2); ++child) {
            StackMetricView *view = [[StackMetricView alloc] initWithFrame:NSZeroRect];
            view.metric = NSMakeSize(50-10*child,20-3*child);
            [stack addView:view inGravity:index == 3 && child >= 2 ? (child == 2 ? 2 : 3) : 1];
            [children addObject:view]; [view release];
        }
        NSRect before = stack.frame;
        NSSize fit = stack.fittingSize;
        if (!NSEqualSizes(fit,expected[index]) || stack.constraints.count != rows[index])
            fprintf(stderr, "case=%u fit=%gx%g rows=%lu expected %gx%g rows=%lu\n", index, fit.width, fit.height,
                    (unsigned long)stack.constraints.count, expected[index].width, expected[index].height,
                    (unsigned long)rows[index]);
        require(NSEqualSizes(fit,expected[index]) && stack.constraints.count == rows[index],
                index, "native gravity and alignment settings");
        require(NSEqualRects(before,stack.frame),index,"gravity settings root query purity");
        for (StackMetricView *child in children)
            require(NSEqualRects(child.frame,NSZeroRect),index,"gravity settings child query purity");
        [stack release];
    }
    const NSSize verticalSizes[] = {{50,38},{50,38},{50,48},{50,38},{50,38},{50,38}};
    const NSUInteger verticalRows[] = {16,13,15,15,17,17};
    for (NSInteger distribution = -1; distribution < 5; ++distribution) {
        NSStackView *stack = [[NSStackView alloc] initWithFrame:NSMakeRect(7,9,80,200)];
        stack.orientation = 1; stack.distribution = distribution;
        for (unsigned child = 0; child < 2; ++child) {
            StackMetricView *view = [[StackMetricView alloc] initWithFrame:NSZeroRect];
            view.metric = child ? NSMakeSize(30,10) : NSMakeSize(50,20);
            [stack addArrangedSubview:view]; [view release];
        }
        NSSize fit = stack.fittingSize;
        require(NSEqualSizes(fit,verticalSizes[distribution+1]) &&
                stack.constraints.count == verticalRows[distribution+1],
                (unsigned)distribution+1,"native vertical distributions");
        [stack release];
    }
    for (unsigned hidden = 0; hidden < 3; ++hidden) {
        NSStackView *stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
        for (unsigned child = 0; child < 2; ++child) {
            StackMetricView *view = [[StackMetricView alloc] initWithFrame:NSZeroRect];
            view.metric = child ? NSMakeSize(30,10) : NSMakeSize(50,20);
            [stack addArrangedSubview:view];
            [view setHidden:hidden == 2 || (hidden == 1 && child == 1)];
            [view release];
        }
        NSSize fit = stack.fittingSize;
        NSSize expectedFit = hidden == 0 ? NSMakeSize(88,20) : hidden == 1 ? NSMakeSize(50,20) : NSZeroSize;
        NSUInteger count = hidden == 0 ? 16 : hidden == 1 ? 11 : 8;
        require(NSEqualSizes(fit,expectedFit) && stack.constraints.count == count,
                hidden,"hidden origin rows and visible chains");
        [stack release];
    }
    // Fill distribution: zero spacing with no visible arranged views.
    const NSSize fillSizes[] = {{0,0},{50,20},{0,0},{50,20}};
    const NSUInteger fillRows[] = {4,7,6,7};
    for (unsigned mode = 0; mode != 4; ++mode) {
        NSStackView *stack = [[NSStackView alloc] initWithFrame:NSMakeRect(0,0,200,40)];
        stack.distribution = 0;
        stack.spacing = 0;
        if (mode == 3) stack.detachesHiddenViews = NO;
        StackMetricView *view = [[StackMetricView alloc] initWithFrame:NSZeroRect];
        view.metric = NSMakeSize(50,20);
        if (mode) [stack addArrangedSubview:view];
        if (mode >= 2) [view setHidden:YES];
        NSRect rootBefore = stack.frame, childBefore = view.frame;
        view.setters = 0;
        NSSize fit = stack.fittingSize;
        require(NSEqualSizes(fit,fillSizes[mode]) && stack.constraints.count == fillRows[mode],
                mode,"Fill zero-spacing visible count");
        require(view.constraints.count == (mode ? 2 : 0),mode,"Fill child intrinsic wrappers");
        require(NSEqualRects(stack.frame,rootBefore) && NSEqualRects(view.frame,childBefore) &&
                !view.setters,mode,"Fill zero-spacing query purity");
        NSUInteger detached = 0, empty = 0;
        for (NSLayoutConstraint *row in stack.constraints) {
            if ([row.identifier isEqualToString:@"NSStackView.Detached"]) {
                ++detached;
                require(row.firstItem == view && row.secondItem == stack &&
                        (row.firstAttribute == 1 || row.firstAttribute == 3) &&
                        row.firstAttribute == row.secondAttribute && row.relation == 0 &&
                        row.multiplier == 1 && row.constant == 0 && row.priority == 250 && row.active,
                        mode,"Fill detached origin row metadata");
            }
            if ([row.identifier hasPrefix:@"NSStackView.Empty."]) {
                ++empty;
                require(row.firstItem == stack && row.secondItem == nil &&
                        (row.firstAttribute == 7 || row.firstAttribute == 8) &&
                        row.secondAttribute == 0 && row.multiplier == 1 && row.constant == 0 &&
                        row.active && ((row.relation == 1 && row.priority == 1000) ||
                        (row.relation == 0 && row.priority == nextafterf(250.0f,0.0f))),
                        mode,"Fill empty dimension row metadata");
            }
        }
        require(detached == (mode == 2 ? 2 : 0) && empty == (mode == 0 || mode == 2 ? 4 : 0),
                mode,"Fill zero-spacing generated row classes");
        [view release];
        [stack release];
    }
    actualPriorityControls();
    puts("PASS native stack settings 22 cases");
}

#ifdef POMLET_PRIVATE_QUERY
@interface FailingStack : NSStackView
@property NSUInteger failAt;
@property NSUInteger attempts;
@end
@implementation FailingStack
- (void)addConstraint:(NSLayoutConstraint *)constraint {
    if (_attempts++ == _failAt)
        [NSException raise:NSInternalInconsistencyException format:@"controlled install failure"];
    [super addConstraint:constraint];
}
@end

static void ownedControls(void) {
    FailingStack *stack = [[FailingStack alloc] initWithFrame:NSZeroRect];
    stack.failAt = NSUIntegerMax;
    for (unsigned child = 0; child != 2; ++child) {
        StackMetricView *view = [[StackMetricView alloc] initWithFrame:NSZeroRect];
        view.metric = child ? NSMakeSize(30,10) : NSMakeSize(50,20);
        [stack addArrangedSubview:view]; [view release];
    }
    NSLayoutConstraint *authored = [NSLayoutConstraint constraintWithItem:stack attribute:7
        relatedBy:1 toItem:nil attribute:0 multiplier:1 constant:0];
    [stack addConstraint:authored];
    (void)stack.fittingSize;
    NSArray *old = [stack.constraints copy];
    stack.spacing = 8;
    (void)stack.fittingSize;
    require([old isEqualToArray:stack.constraints],0,"unchanged installed row identities");
    stack.distribution = 0; stack.attempts = 0; stack.failAt = 1;
    BOOL threw = NO;
    @try { (void)stack.fittingSize; } @catch (NSException *exception) { threw = YES; }
    require(threw && stack.needsUpdateConstraints && stack.constraints.count == old.count,
            0,"failed install rolls back and stays pending");
    for (NSLayoutConstraint *row in old)
        require(row.active && [stack.constraints containsObject:row],0,"old ledger survives failed replacement");
    stack.failAt = NSUIntegerMax;
    (void)stack.fittingSize;
    require(stack.constraints.count == 14 && authored.active && [stack.constraints containsObject:authored],
            0,"authored constraint survives successful replacement");
    stack.alignment = 12; threw = NO;
    @try { (void)stack.fittingSize; } @catch (NSException *exception) { threw = YES; }
    require(threw && stack.needsUpdateConstraints && stack.constraints.count == 14,
            0,"unsupported setting fails before ledger mutation");
    [old release]; [stack release];
    puts("PASS owned stack transaction controls");
}
#endif


int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
#ifdef POMLET_PRIVATE_QUERY
        ownedControls();
#else
        extraControls();
        unsigned count = sizeof(cases) / sizeof(cases[0]);
        for (unsigned i = 0; i < count; ++i) {
            const StackCase *c = &cases[i];
            NSStackView *stack = [[NSStackView alloc] initWithFrame:NSMakeRect(7,9,c->width,40)];
            stack.distribution = c->distribution;
            StackMetricView *a = [[StackMetricView alloc] initWithFrame:NSMakeRect(1,2,0,0)];
            StackMetricView *b = [[StackMetricView alloc] initWithFrame:NSMakeRect(3,4,0,0)];
            a.metric = NSMakeSize(50,20); b.metric = NSMakeSize(30,10);
            if (c->priorities) {
                [a setContentHuggingPriority:c->priorities == 1 ? 100 : 900 forOrientation:0];
                [b setContentHuggingPriority:c->priorities == 1 ? 900 : 100 forOrientation:0];
                [a setContentCompressionResistancePriority:c->priorities == 1 ? 100 : 900 forOrientation:0];
                [b setContentCompressionResistancePriority:c->priorities == 1 ? 900 : 100 forOrientation:0];
            }
            if (c->grouping == 0) {
                [stack addArrangedSubview:a]; [stack addArrangedSubview:b];
            } else {
                [stack addView:a inGravity:c->grouping == 1 ? 1 : 2];
                [stack addView:b inGravity:c->grouping == 1 ? 3 : 2];
            }
            NSRect before = stack.frame, beforeA = a.frame, beforeB = b.frame;
            a.setters = b.setters = 0;
            NSSize fit = stack.fittingSize;
            require(fabs(fit.width-c->fitWidth)<1e-7 && fabs(fit.height-c->fitHeight)<1e-7, i, "fitting size");
            require(stack.constraints.count == c->rowCount, i, "observable root rows");
            require(a.constraints.count == 2 && b.constraints.count == 2, i, "child intrinsic wrappers");
            require(NSEqualRects(before,stack.frame) && NSEqualRects(beforeA,a.frame) &&
                    NSEqualRects(beforeB,b.frame) && !a.setters && !b.setters, i, "pure fitting query");
            printf("CASE index=%u fitting=%g,%g rows=%lu\n",i,fit.width,fit.height,(unsigned long)stack.constraints.count);
            [a release]; [b release]; [stack release];
        }
        printf("PASS stack generated constraints %u cases\n", count);
#endif
    }
    return 0;
}
