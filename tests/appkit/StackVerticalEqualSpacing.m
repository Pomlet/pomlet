#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

@interface EqualGapItem:NSView
@property NSSize metric;
@end
@implementation EqualGapItem
- (NSSize)intrinsicContentSize { return _metric; }
@end

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    for (unsigned count=2; count<=3; ++count) {
        for (unsigned spacing=0; spacing<=24; spacing+=12) {
            NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,240,240)
                styleMask:0 backing:NSBackingStoreBuffered defer:NO];
            window.releasedWhenClosed=NO;
            NSMutableArray *items=[NSMutableArray array];
            for(unsigned i=0;i<count;++i) {
                EqualGapItem *item=[[[EqualGapItem alloc] initWithFrame:NSZeroRect] autorelease];
                item.metric=NSMakeSize(30+i*10,20+i*10);
                [items addObject:item];
            }
            NSStackView *stack=[NSStackView stackViewWithViews:items];
            stack.orientation=NSUserInterfaceLayoutOrientationVertical;
            stack.distribution=NSStackViewDistributionEqualSpacing;
            stack.alignment=NSLayoutAttributeCenterX;
            stack.spacing=spacing;
            stack.translatesAutoresizingMaskIntoConstraints=NO;
            NSView *host=window.contentView;
            [host addSubview:stack];
            NSSize natural=stack.fittingSize;
            [NSLayoutConstraint activateConstraints:@[
                [stack.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:20],
                [stack.topAnchor constraintEqualToAnchor:host.topAnchor constant:20],
                [stack.widthAnchor constraintEqualToConstant:200],
                [stack.heightAnchor constraintEqualToConstant:180]]];
            [window layoutIfNeeded];
            [host layoutSubtreeIfNeeded];
            NSSize fit=stack.fittingSize;
            printf("count=%u spacing=%u natural=%g,%g fit=%g,%g flipped=%d",count,spacing,natural.width,natural.height,fit.width,fit.height,stack.flipped);
            for(NSView *item in items) printf(" frame=%g,%g,%g,%g",item.frame.origin.x,item.frame.origin.y,item.frame.size.width,item.frame.size.height);
            puts("");fflush(stdout);
            assert(fabs(natural.width-(count==2 ? 40 : 50))<1e-6);
            assert(fabs(natural.height-((count==2 ? 50 : 90)+(count-1)*spacing))<1e-6);
            assert(fabs(fit.width-200)<1e-6 && fabs(fit.height-180)<1e-6);
            NSRect two[] = {NSMakeRect(85,160,30,20), NSMakeRect(80,0,40,30)};
            NSRect three[] = {NSMakeRect(85,160,30,20), NSMakeRect(80,85,40,30), NSMakeRect(75,0,50,40)};
            for(unsigned i=0;i<count;++i) {
                NSRect frame=[[items objectAtIndex:i] frame];
                NSRect expected=count==2 ? two[i] : three[i];
                assert(fabs(frame.origin.x-expected.origin.x)<1e-6 && fabs(frame.origin.y-expected.origin.y)<1e-6);
                assert(fabs(frame.size.width-expected.size.width)<1e-6 && fabs(frame.size.height-expected.size.height)<1e-6);
            }
            assert(!window.visible);
            [window release];
        }
    }
} }
