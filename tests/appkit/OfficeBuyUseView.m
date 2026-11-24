#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>

@interface NSObject (OwnedBuyUseView)
- (id)initWithWindowController:(id)controller variant:(NSUInteger)variant;
@end

static NSBundle *officeResources;

static NSBundle *wordMainBundle(id receiver, SEL selector) {
    return officeResources;
}

// Office resolves panel strings through its main application bundle. This
// standalone process uses the installed Word resources, without starting Word,
// authenticating, opening a cache or invoking an activation operation.
int main(void) {
    alarm(20);
    @autoreleasepool {
        officeResources = [[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app"] retain];
        if (officeResources == nil) return 2;

        Method mainBundle = class_getClassMethod([NSBundle class], @selector(mainBundle));
        IMP original = method_setImplementation(mainBundle, (IMP)wordMainBundle);
        NSBundle *office = [NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso99.framework"];
        if (![office load]) return 2;
        [NSApplication sharedApplication];
        Class type = NSClassFromString(@"BuyUseViewController");
        if (type == Nil) return 3;

        id controller = [[type alloc] initWithWindowController:nil variant:1];
        NSView *view = [controller view];
        BOOL loaded = view != nil && [[view subviews] count] > 0;
        printf("OFFICE BUY USE viewLoaded=%d childCount=%lu\n", loaded, (unsigned long)[[view subviews] count]);
        [controller release];
        method_setImplementation(mainBundle, original);
        [officeResources release];
        officeResources = nil;
        return loaded ? 0 : 1;
    }
}
