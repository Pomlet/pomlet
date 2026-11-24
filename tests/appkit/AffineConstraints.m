#import <AppKit/AppKit.h>
#import "NSDarlingAffineConstraint.h"
#import "NSViewFittingSize.h"
#include <math.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

static NSDarlingAffineTerm anchor(id view, NSInteger attribute, double coefficient) {
    NSDarlingAffineTerm term = {NSDarlingAffineAnchorTerm, view, attribute, coefficient};
    return term;
}

static NSDarlingAffineTerm scalar(NSDarlingLayoutScalar *token, double coefficient) {
    NSDarlingAffineTerm term = {NSDarlingAffineScalarTerm, token, 0, coefficient};
    return term;
}

static NSDarlingAffineConstraint *row(NSView *scope, NSDarlingAffineTerm *terms,
                                    NSUInteger count, CGFloat constant) {
    return [[[NSDarlingAffineConstraint alloc] initWithScope:scope terms:terms count:count
        relation:0 constant:constant priority:1000] autorelease];
}

static NSView *view(void) {
    NSView *result = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    [result setTranslatesAutoresizingMaskIntoConstraints:NO];
    return result;
}

static void query(void) {
    NSView *root = view();
    NSView *a = view();
    NSView *b = view();
    [root addSubview:a];
    [root addSubview:b];
    NSDarlingLayoutScalar *token = [[[NSDarlingLayoutScalar alloc] initWithScope:root] autorelease];
    NSDarlingAffineTerm scalarTerms[] = {scalar(token, 1)};
    NSDarlingAffineConstraint *value = row(root, scalarTerms, 1, 9);
    [value setActive:YES];
    NSDarlingAffineTerm aTerms[] = {anchor(a, 7, 1), scalar(token, -2)};
    NSDarlingAffineTerm bTerms[] = {anchor(b, 7, 1), scalar(token, -3)};
    [row(root, aTerms, 2, 0) setActive:YES];
    [row(root, bTerms, 2, 0) setActive:YES];
    NSDarlingAffineTerm rootTerms[] = {anchor(root, 7, 1), anchor(a, 7, -1), anchor(b, 7, -1)};
    NSDarlingAffineConstraint *total = row(root, rootTerms, 3, 0);
    [total setActive:YES];
    NSRect beforeA = [a frame], beforeB = [b frame], beforeRoot = [root frame];
    NSSize size = NSMakeSize(-33, -44); NSError *error = nil;
    check(NSViewCalculateFittingSize(root, &size, &error) && fabs(size.width - 45) < 1e-7,
          "shared scalar identity solves all rows");
    check(NSEqualRects(beforeA, [a frame]) && NSEqualRects(beforeB, [b frame]) &&
          NSEqualRects(beforeRoot, [root frame]), "query never applies frames");
    check([value isActive] && [[root constraints] containsObject:value], "scalar-only row installs on scope");
    check([total firstItem] == nil && [total secondItem] == nil &&
          [total firstAttribute] == 0 && [total secondAttribute] == 0, "binary metadata remains empty");
    [a removeFromSuperview];
    check(![total isActive], "removing any mathematical endpoint removes ancestor row");
    check([value isActive], "unrelated scalar-only row survives child removal");
    [value setActive:NO];
    check(![value isActive] && ![[root constraints] containsObject:value], "deactivate uses actual owner");
    [value setActive:YES];
    check([value isActive], "scalar-only row can reactivate");
}

static void thirdEndpointAndTransfer(void) {
    NSView *root = view(), *a = view(), *b = view(), *c = view(), *other = view();
    [root addSubview:a]; [root addSubview:b]; [root addSubview:c];
    NSDarlingAffineTerm terms[] = {anchor(a, 7, 1), anchor(b, 7, -1), anchor(c, 7, -1)};
    NSDarlingAffineConstraint *constraint = row(root, terms, 3, 0);
    [constraint setActive:YES];
    [other addSubview:c];
    check(![constraint isActive] && ![[root constraints] containsObject:constraint],
          "reparent third endpoint immediately removes affine row");
    BOOL threw = NO;
    @try { [constraint setActive:YES]; } @catch (NSException *e) { threw = YES; }
    check(threw && ![constraint isActive], "disconnected activation rejects without becoming active");
}

static void numericFailure(void) {
    NSView *root = view(), *child = view();
    [root addSubview:child];
    NSDarlingAffineTerm huge[] = {anchor(child, 7, 1)};
    NSDarlingAffineTerm tiny[] = {anchor(root, 7, 1), anchor(child, 7, -1e-9)};
    [row(root, huge, 1, 1e9) setActive:YES];
    [row(root, tiny, 2, 0) setActive:YES];
    NSSize size = NSMakeSize(77, 88); NSError *error = nil;
    check(!NSViewCalculateFittingSize(root, &size, &error) && error != nil &&
          NSEqualSizes(size, NSMakeSize(77, 88)), "required residual failure preserves output");
}

static void weakLifetime(void) {
    NSDarlingAffineConstraint *escaped = nil;
    NSDarlingLayoutScalar *token = nil;
    @autoreleasepool {
        NSView *root = [[NSView alloc] initWithFrame:NSZeroRect];
        token = [[NSDarlingLayoutScalar alloc] initWithScope:root];
        NSDarlingAffineTerm terms[] = {scalar(token, 1)};
        escaped = [row(root, terms, 1, 10) retain];
        [escaped setActive:YES];
        [root release];
    }
    check(![escaped isActive] && [token _darlingScope] == nil, "owner dies without row or scalar retain cycle");
    BOOL threw = NO;
    @try { [escaped setActive:YES]; } @catch (NSException *e) { threw = YES; }
    check(threw && ![escaped isActive], "expired scoped row rejects activation safely");
    [escaped release]; [token release];

    @autoreleasepool {
        NSView *root = view(), *other = view();
        NSDarlingLayoutScalar *wrong = [[[NSDarlingLayoutScalar alloc] initWithScope:other] autorelease];
        NSDarlingAffineTerm terms[] = {scalar(wrong, 1)};
        threw = NO;
        @try { row(root, terms, 1, 0); } @catch (NSException *e) { threw = YES; }
        check(threw, "mixed scope scalar rejected");
    }
}

static void zeroPriorityAndWeakAnchor(void) {
    NSView *root = view();
    NSDarlingAffineTerm term = anchor(root, 7, 1);
    NSDarlingAffineConstraint *constraint = [[[NSDarlingAffineConstraint alloc]
        initWithScope:root terms:&term count:1 relation:0 constant:12 priority:0] autorelease];
    [constraint setActive:YES];
    NSSize result; NSError *error = nil;
    check([constraint priority] == 0 && NSViewCalculateFittingSize(root, &result, &error),
          "zero priority shares portable model range");

    NSDarlingAffineConstraint *escaped = nil;
    @autoreleasepool {
        NSView *endpoint = [[NSView alloc] initWithFrame:NSZeroRect];
        NSDarlingAffineTerm weakTerm = anchor(endpoint, 7, 1);
        escaped = [row(root, &weakTerm, 1, 0) retain];
        [endpoint release];
    }
    BOOL threw = NO;
    @try { [escaped _darlingConstraintItems]; } @catch (NSException *e) { threw = YES; }
    check(threw, "weak anchor slot clears without dropping term");
    [escaped release];
}

int main(void) {
    @autoreleasepool {
        query(); thirdEndpointAndTransfer(); numericFailure(); weakLifetime(); zeroPriorityAndWeakAnchor();
        printf("PASS affine provider %u checks\n", checks);
    }
    return 0;
}
