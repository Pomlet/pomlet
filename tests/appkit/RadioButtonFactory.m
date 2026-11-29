#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>
@interface RadioTarget:NSObject
@property unsigned clicks;
- (void)clicked:(id)sender;
@end
@implementation RadioTarget
- (void)clicked:(id)sender { ++_clicks; }
@end
@interface CustomRadio:NSButton
@end
@implementation CustomRadio
@end
int main(void) {@autoreleasepool {
    [NSApplication sharedApplication];
    RadioTarget *target=[[[RadioTarget alloc] init] autorelease];
    NSButton *button=[CustomRadio radioButtonWithTitle:@"Do not send optional data"
        target:target action:@selector(clicked:)];
    assert([button isKindOfClass:[CustomRadio class]]);
    assert([button.title isEqualToString:@"Do not send optional data"]);
    assert(button.target==target && sel_isEqual(button.action,@selector(clicked:)));
    printf("radio position=%lu state=%ld border=%d frame=%g,%g intrinsic=%g,%g\n",
        (unsigned long)button.imagePosition,(long)button.state,button.bordered,
        button.frame.size.width,button.frame.size.height,
        button.intrinsicContentSize.width,button.intrinsicContentSize.height);
    fflush(stdout);
    // The control sits left of the title; whether macOS reports NSImageLeft or NSImageLeading is unrecorded.
    assert((button.imagePosition==NSImageLeading || button.imagePosition==NSImageLeft) && button.state==NSControlStateValueOff);
    assert(!button.bordered && button.frame.size.width>0 && button.frame.size.height>0);
    NSEdgeInsets insets=button.alignmentRectInsets;
    assert(NSEqualSizes(NSMakeSize(button.frame.size.width-insets.left-insets.right,
        button.frame.size.height-insets.top-insets.bottom),button.intrinsicContentSize));
    [button performClick:nil];
    assert(target.clicks==1 && button.state==NSControlStateValueOn);
    puts("PASS radio button constructor subclass, label, target/action and activation");
}}
