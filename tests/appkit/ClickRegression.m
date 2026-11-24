#import <AppKit/AppKit.h>
#include <stdio.h>
#include <assert.h>
@interface Recorder:NSObject
@property(nonatomic) NSInteger calls;
- (void)fire:(NSClickGestureRecognizer *)sender;
@end
@implementation Recorder
- (void)fire:(NSClickGestureRecognizer *)sender {
    _calls++;
    fprintf(stderr,"ACTION %ld state%ld required%ld\n",(long)_calls,(long)sender.state,(long)sender.numberOfClicksRequired);
}
@end
static NSInteger destroyedTargets;
@interface TemporaryTarget:NSObject
- (void)fire:(id)sender;
@end
@implementation TemporaryTarget
- (void)fire:(id)sender {}
- (void)dealloc { destroyedTargets++; [super dealloc]; }
@end
@interface ClickView:NSView
@end
@implementation ClickView
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)mouseDown:(NSEvent *)event { fprintf(stderr,"DOWN %ld\n",(long)event.clickCount); }
- (void)mouseUp:(NSEvent *)event { fprintf(stderr,"UP %ld\n",(long)event.clickCount); }
@end
static void sendClickEvent(NSWindow *window,NSEventType type,NSInteger count,double time) {
    NSEvent *event=[NSEvent mouseEventWithType:type location:NSMakePoint(40,40) modifierFlags:0 timestamp:time windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:count pressure:0];
    [window sendEvent:event];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}
int main(void) {
    NSAutoreleasePool *pool=[NSAutoreleasePool new]; [NSApplication sharedApplication];
    NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,100,100) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    ClickView *view=[[ClickView alloc] initWithFrame:NSMakeRect(0,0,100,100)]; window.contentView=view;
    Recorder *recorder=[Recorder new];
    NSClickGestureRecognizer *click=[[NSClickGestureRecognizer alloc] initWithTarget:recorder action:@selector(fire:)];
    [view addGestureRecognizer:click];
    [window orderBack:nil];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    fprintf(stderr,"DEFAULTS count%ld buttons%lu touches%ld delays%d state%ld view%d\n",(long)click.numberOfClicksRequired,(unsigned long)click.buttonMask,(long)click.numberOfTouchesRequired,click.delaysPrimaryMouseButtonEvents,(long)click.state,click.view==view);
    for(NSInteger required=1;required<=2;required++) {
        click.numberOfClicksRequired=required; recorder.calls=0;
        fprintf(stderr,"REQUIRED %ld\n",(long)required);
        for(NSInteger count=1;count<=4;count++) { sendClickEvent(window,NSEventTypeLeftMouseDown,count,10+count*.1); sendClickEvent(window,NSEventTypeLeftMouseUp,count,10+count*.1+.01); }
        fprintf(stderr,"TOTAL %ld\n",(long)recorder.calls);
        assert(recorder.calls==(required==1?4:2));
    }
    [view addGestureRecognizer:click];
    assert([view gestureRecognizers].count==1);
    click.numberOfClicksRequired=1;
    NSInteger previous=recorder.calls;
    NSEvent *down=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(40,40) modifierFlags:0 timestamp:19 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:0];
    NSEvent *drag=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:NSMakePoint(70,70) modifierFlags:0 timestamp:19.01 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:0];
    [window sendEvent:down]; [window sendEvent:drag];
    sendClickEvent(window,NSEventTypeLeftMouseUp,1,19.02);
    assert(recorder.calls==previous);
    NSAutoreleasePool *weakPool=[NSAutoreleasePool new];
    TemporaryTarget *temporary=[TemporaryTarget new];
    NSClickGestureRecognizer *weakClick=[[NSClickGestureRecognizer alloc] initWithTarget:temporary action:@selector(fire:)];
    weakClick.delegate=(id)temporary;
    [temporary release];
    [weakPool drain];
    assert(destroyedTargets==1 && weakClick.target==nil && weakClick.delegate==nil);
    [weakClick release];
    click.enabled=NO; NSInteger prior=recorder.calls;
    sendClickEvent(window,NSEventTypeLeftMouseDown,2,20);
    sendClickEvent(window,NSEventTypeLeftMouseUp,2,20.01);
    assert(recorder.calls==prior);
    click.enabled=YES;
    click.numberOfClicksRequired=1;
    ClickView *replacement=[[ClickView alloc] initWithFrame:NSMakeRect(0,0,100,100)];
    [replacement addGestureRecognizer:click];
    assert(click.view==replacement && [view gestureRecognizers].count==0);
    [replacement removeGestureRecognizer:click]; [replacement release];
    [view addGestureRecognizer:click];
    [view removeGestureRecognizer:click]; fprintf(stderr,"DETACH %d\n",click.view==nil);
    [window orderOut:nil];
    fprintf(stderr,"ClickRegression PASS\n");
    [click release]; [recorder release]; window.contentView=nil; [view release]; [window release]; [pool drain];
}
