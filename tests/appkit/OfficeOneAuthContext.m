#import <AppKit/NSApplication.h>
#import <AppKit/NSViewController.h>
#import <AppKit/NSView.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <stdio.h>
#include <unistd.h>

@protocol OneAuthContextFactory
+ (long long)createUxContextWithController:(NSViewController *)controller;
+ (void)releaseUxContext:(long long)context;
@end

// Exercise native UI-context ownership only. This does not start authentication
// or establish that a browser can navigate or render.
int main(void) {
    alarm(15);
    @autoreleasepool {
        void *library = dlopen("/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework/Versions/A/mso30", RTLD_LAZY | RTLD_GLOBAL);
        if (!library) { puts("OneAuth context: library missing"); return 2; }
        [NSApplication sharedApplication];
        Class type = NSClassFromString(@"MALOneAuth");
        Method factory = class_getClassMethod(type, @selector(createUxContextWithController:));
        printf("OneAuth context: class=%d factory=%d signature=%s\n", type != Nil, factory != NULL, factory ? method_getTypeEncoding(factory) : "missing");
        if (!factory || method_getTypeEncoding(factory)[0] != 'q') {
            puts("OneAuth context: factory signature unavailable"); return 3;
        }
        @try {
            NSViewController *host = [[NSViewController alloc] initWithNibName:nil bundle:nil];
            host.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 580, 672)] autorelease];
            puts("OneAuth context: creating"); fflush(stdout);
            long long context = [(id<OneAuthContextFactory>)type createUxContextWithController:host];
            printf("OneAuth context: created=%d childViews=%lu\n", context != 0,
                (unsigned long)[host.view.subviews count]); fflush(stdout);
            if (context)
                [(id<OneAuthContextFactory>)type releaseUxContext:context];
            [host release];
            return context ? 0 : 4;
        } @catch (NSException *exception) {
            printf("OneAuth context: exception=%s\n", exception.name.UTF8String);
            return 5;
        }
    }
}
