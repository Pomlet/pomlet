#import <AppKit/AppKit.h>
#import <StoreKit/StoreKit.h>
#include <stdio.h>

@interface ProductRequestDelegate : NSObject <SKProductsRequestDelegate> {
@public
    unsigned failures, finishes, responses;
    BOOL validFailure;
}
@end

@implementation ProductRequestDelegate
- (void)request:(SKRequest *)request didFailWithError:(NSError *)error {
    failures++;
    validFailure = [request isKindOfClass:[SKProductsRequest class]] &&
        [[error domain] isEqualToString:SKErrorDomain] && error.code == SKErrorUnknown;
}
- (void)requestDidFinish:(SKRequest *)request { finishes++; }
- (void)productsRequest:(SKProductsRequest *)request didReceiveResponse:(SKProductsResponse *)response {
    responses++;
}
@end

static void drain(NSRunLoopMode mode) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:0.1];
    while ([until timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:mode beforeDate:until];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        ProductRequestDelegate *delegate = [ProductRequestDelegate new];
        SKProductsRequest *request = [[SKProductsRequest alloc]
            initWithProductIdentifiers:[NSSet setWithObject:@"org.pomlet.fixture.product"]];
        BOOL initialized = [request isKindOfClass:[SKProductsRequest class]] &&
            [request isKindOfClass:[SKRequest class]];
        request.delegate = delegate;
        BOOL assigned = request.delegate == delegate;
        [request start];
        [request start];
        BOOL asynchronous = delegate->failures == 0;
        drain(NSModalPanelRunLoopMode);
        BOOL failed = delegate->failures == 1 && delegate->validFailure &&
            delegate->finishes == 0 && delegate->responses == 0;
        [request start];
        drain(NSDefaultRunLoopMode);
        BOOL once = delegate->failures == 1;

        SKProductsRequest *cancelled = [[SKProductsRequest alloc]
            initWithProductIdentifiers:[NSSet set]];
        cancelled.delegate = delegate;
        [cancelled start];
        [cancelled cancel];
        drain(NSDefaultRunLoopMode);
        BOOL cancellation = delegate->failures == 1;

        SKProductsRequest *orphan = [[SKProductsRequest alloc]
            initWithProductIdentifiers:[NSSet set]];
        ProductRequestDelegate *ephemeral = [ProductRequestDelegate new];
        orphan.delegate = ephemeral;
        [orphan start];
        [ephemeral release];
        BOOL weak = orphan.delegate == nil;
        drain(NSDefaultRunLoopMode);

        printf("Product request: init=%d delegate=%d async=%d error=%d once=%d cancel=%d weak=%d\n",
            initialized, assigned, asynchronous, failed, once, cancellation, weak);
        [orphan release];
        [cancelled release];
        [request release];
        [delegate release];
        return initialized && assigned && asynchronous && failed && once && cancellation && weak ? 0 : 2;
    }
}
