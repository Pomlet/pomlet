#import <AppKit/AppKit.h>
#include <stdio.h>
#include <assert.h>
int main(void) {
 NSAutoreleasePool *pool=[NSAutoreleasePool new];
 NSView *view=[[NSView alloc] initWithFrame:NSZeroRect];
 view.toolTip=@"Resize tooltip";
 view.frame=NSMakeRect(0,0,100,100);
 [view updateTrackingAreas];
 fprintf(stderr,"Native tooltip=%s tracking=%lu\n",[view.toolTip UTF8String],(unsigned long)view.trackingAreas.count);
 for(NSTrackingArea *area in view.trackingAreas) fprintf(stderr,"Native rect=%s options=%lu\n",[NSStringFromRect(area.rect) UTF8String],(unsigned long)area.options);
 assert([view.toolTip isEqualToString:@"Resize tooltip"]);
 [view release];[pool drain];
 fprintf(stderr,"TooltipResizeReference PASS\n");
}
