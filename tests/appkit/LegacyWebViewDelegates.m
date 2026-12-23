// A legacy WebView keeps its UI, resource load, download, frame load, policy and
// editing delegates without retaining them, and nib outlets connect to them.
// Its mainFrame is one WebFrame for the view's lifetime, named after the view's
// frame name, with no parent or children, and loads through it report to the
// frame load delegate for that frame, as the WebView, WebFrame and
// WebFrameLoadDelegate references document. The load goes to a closed local
// port, so it fails provisionally.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <stdio.h>

@interface LoadDelegate : NSObject <WebFrameLoadDelegate, WebUIDelegate, WebPolicyDelegate>
@property (retain) NSMutableArray *events;
@property (assign) WebFrame *frame;
@end

@implementation LoadDelegate
- (void)webView:(WebView *)sender didStartProvisionalLoadForFrame:(WebFrame *)frame {
    [self.events addObject:@"start"];
    self.frame = frame;
}

- (void)webView:(WebView *)sender didFailProvisionalLoadWithError:(NSError *)error forFrame:(WebFrame *)frame {
    [self.events addObject:frame == self.frame && error != nil ? @"fail" : @"fail-wrong-frame"];
}

- (void)webView:(WebView *)sender didCommitLoadForFrame:(WebFrame *)frame {
    [self.events addObject:@"commit"];
}

- (void)webView:(WebView *)sender didFinishLoadForFrame:(WebFrame *)frame {
    [self.events addObject:@"finish"];
}

- (void)dealloc {
    [_events release];
    [super dealloc];
}
@end

@interface Owner : NSObject
@property (assign) WebView *webView;
@end

@implementation Owner
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        WebView *view = [[[WebView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100) frameName:@"main" groupName:nil] autorelease];
        LoadDelegate *delegate = [[[LoadDelegate alloc] init] autorelease];
        delegate.events = [NSMutableArray array];
        NSUInteger retainCount = delegate.retainCount;

        view.frameLoadDelegate = delegate;
        view.UIDelegate = delegate;
        view.policyDelegate = delegate;
        view.resourceLoadDelegate = delegate;
        view.downloadDelegate = delegate;
        view.editingDelegate = delegate;
        BOOL delegates = view.frameLoadDelegate == delegate && view.UIDelegate == delegate &&
            view.policyDelegate == delegate && view.resourceLoadDelegate == delegate &&
            view.downloadDelegate == delegate && view.editingDelegate == delegate &&
            delegate.retainCount == retainCount;

        [view setValue:nil forKey:@"UIDelegate"];
        BOOL outlet = view.UIDelegate == nil;
        [view setValue:delegate forKey:@"UIDelegate"];
        outlet = outlet && view.UIDelegate == delegate;

        WebFrame *frame = view.mainFrame;
        BOOL mainFrame = frame != nil && view.mainFrame == frame && frame.webView == view &&
            [frame.name isEqual:@"main"] && frame.parentFrame == nil && frame.childFrames.count == 0 &&
            [frame findFrameNamed:@"_top"] == frame && [frame findFrameNamed:@"main"] == frame &&
            [frame findFrameNamed:@"other"] == nil;

        [frame loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:9/"]]];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
        while (delegate.events.count < 2 && deadline.timeIntervalSinceNow > 0)
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        BOOL frameLoad = [delegate.events isEqual:(@[@"start", @"fail"])] && delegate.frame == frame;

        printf("Legacy WebView delegates: delegates=%d outlet=%d mainFrame=%d frameLoad=%d (%s)\n",
               delegates, outlet, mainFrame, frameLoad, [delegate.events componentsJoinedByString:@","].UTF8String);
        return delegates && outlet && mainFrame && frameLoad ? 0 : 2;
    }
}
