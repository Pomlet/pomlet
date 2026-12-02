#import <Foundation/Foundation.h>
#ifndef POMLET_OWNED_PROVIDER
#import <StoreKit/StoreKit.h>
#endif
#import <dispatch/dispatch.h>
#import <objc/runtime.h>
#ifdef POMLET_OWNED_PROVIDER
#define SKStoreReviewController PomletOwnedStoreReviewController
#import "../../src/frameworks/StoreKit/src/SKStoreReviewController.m"
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#ifndef POMLET_NATIVE
#include <dlfcn.h>
#endif

int main(void) {
    @autoreleasepool {
        SEL selector = @selector(requestReview);
        if (![SKStoreReviewController respondsToSelector:selector]) {
            fputs("FAIL missing review request class method\n", stderr);
            return 1;
        }
        Method method = class_getClassMethod([SKStoreReviewController class], selector);
        assert(method != NULL && method_getNumberOfArguments(method) == 2);
        char result[16] = {0};
        method_getReturnType(method, result, sizeof(result));
        assert(strcmp(result, "v") == 0);
#ifndef POMLET_NATIVE
        Dl_info image = {0};
        assert(dladdr((const void *)method_getImplementation(method), &image) != 0);
        printf("REVIEW implementation=%s\n", image.dli_fname);
        for (unsigned i = 0; i < 20; i++) {
            [SKStoreReviewController requestReview];
        }
        dispatch_semaphore_t completed = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            @autoreleasepool {
                for (unsigned i = 0; i < 20; i++) {
                    [SKStoreReviewController requestReview];
                }
            }
            dispatch_semaphore_signal(completed);
        });
        assert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        dispatch_release(completed);
        assert(NSClassFromString(@"NSApplication") == nil);
        puts("REVIEW VOID MAIN/BACKGROUND NO APPKIT PASS");
#else
        puts("REVIEW NATIVE RESPONDS VOID SIGNATURE ONLY PASS");
#endif
    }
    return 0;
}
