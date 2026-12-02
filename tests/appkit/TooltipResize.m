#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
@interface NSObject (TooltipFixture)
+ (NSWindow *)sharedToolTipWindow;
- (NSString *)toolTip;
- (id)_trackingArea;
@end
static NSInteger destroyedViews;
@interface TooltipView:NSView
@end
@implementation TooltipView
- (void)dealloc { destroyedViews++; [super dealloc]; }
@end
static void spin(double seconds) { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }
static void ready(const char *stage) { fprintf(stderr,"Tooltip READY %s\n",stage); fflush(stderr); }
static void waitPopup(NSWindow *tip,const char *stage) {
    double deadline=NSProcessInfo.processInfo.systemUptime+30;
    while (tip.isVisible && NSProcessInfo.processInfo.systemUptime<deadline) spin(.02);
    assert(!tip.isVisible);
    fprintf(stderr,"Tooltip HIDDEN %s\n",stage);fflush(stderr);
    while (!tip.isVisible && NSProcessInfo.processInfo.systemUptime<deadline) spin(.02);
    assert(tip.isVisible);
}
static void shown(NSWindow *tip,NSString *text) {
    fprintf(stderr,"Tooltip visible=%d text=%s frame=%s\n",tip.isVisible,[[(id)tip toolTip] UTF8String],[NSStringFromRect(tip.frame) UTF8String]);
    assert(tip.isVisible && [[(id)tip toolTip] isEqualToString:text]);
}
int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100,100,240,100) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    window.title = @"Pomlet isolated tooltip fixture";
    window.acceptsMouseMovedEvents = YES;
    NSView *view=[[TooltipView alloc] initWithFrame:NSZeroRect];
    [window.contentView addSubview:view];
    view.toolTip = @"Actual hover tooltip";
    view.frame=NSMakeRect(0,0,100,100);
    [window orderFront:nil];
    NSWindow *tip = [NSClassFromString(@"NSToolTipWindow") sharedToolTipWindow];
    ready("visible");waitPopup(tip,"visible");
    shown(tip,@"Actual hover tooltip");
    NSTrackingArea *originalArea=[view.trackingAreas objectAtIndex:0];
    view.frame=NSMakeRect(0,0,240,100);
    assert([view.trackingAreas objectAtIndex:0]==originalArea);
    ready("resized");waitPopup(tip,"resized");
    shown(tip,@"Actual hover tooltip");
    NSWindow *other=[[NSWindow alloc] initWithContentRect:NSMakeRect(500,400,50,50) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    other.contentView.toolTip=@"Other window";
    other.contentView.toolTip=nil;
    assert(tip.isVisible && [(id)tip _trackingArea]!=nil);
    [other release];
    view.toolTip = nil; spin(.1);
    assert(!tip.isVisible && [(id)tip _trackingArea]==nil);
    fprintf(stderr,"Tooltip clear/unrelated PASS\n");
    NSToolTipTag tag=[view addToolTipRect:NSMakeRect(0,0,100,100) owner:@"Remove one" userData:NULL];
    ready("legacyoutside");spin(2.5);
    assert(!tip.isVisible);
    fprintf(stderr,"Tooltip explicit region PASS\n");
    ready("remove");waitPopup(tip,"remove");
    shown(tip,@"Remove one");
    [view removeToolTip:tag];spin(.1);
    assert(!tip.isVisible && [(id)tip _trackingArea]==nil);
    fprintf(stderr,"Tooltip remove PASS\n");
    view.toolTip=@"Pending";
    ready("pending");spin(.4);
    assert(!tip.isVisible);
    view.toolTip=nil;spin(2.3);
    assert(!tip.isVisible && [(id)tip _trackingArea]==nil);
    fprintf(stderr,"Tooltip cancelled timer PASS\n");
    view.toolTip=@"Deallocated owner";
    ready("dealloc");waitPopup(tip,"dealloc");
    shown(tip,@"Deallocated owner");
    [view removeFromSuperview];[view release];
    [pool drain];pool=[NSAutoreleasePool new];spin(.1);
    assert(destroyedViews==1);
    assert(!tip.isVisible && [(id)tip _trackingArea]==nil);
    fprintf(stderr,"Tooltip dealloc PASS\n");
    [window orderOut:nil];[window release];[pool drain];
    fprintf(stderr,"TooltipResize PASS\n");
}
