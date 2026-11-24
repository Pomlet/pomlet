#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void require(BOOL condition, unsigned mode, const char *message) {
    if (!condition) {
        fprintf(stderr,"FAIL mask fitting scope case=%u %s\n",mode,message);
        exit(1);
    }
}

static void run(unsigned mode) {
    @autoreleasepool {
        const NSUInteger masks[] = {0,2,16,18,2,0,1,0};
        const NSSize rootSizes[] = {{0,0},{320,0},{0,240},{320,240},{0,0},{0,0},{0,0},{0,0}};
        NSView *root = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *host = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *layer = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *content = [[NSView alloc] initWithFrame:NSZeroRect];
        root.translatesAutoresizingMaskIntoConstraints = NO;
        host.translatesAutoresizingMaskIntoConstraints = YES;
        layer.translatesAutoresizingMaskIntoConstraints = mode != 7;
        content.translatesAutoresizingMaskIntoConstraints = YES;
        host.autoresizingMask = masks[mode];
        layer.autoresizingMask = 18;
        content.autoresizingMask = 18;
        [root addSubview:host];
        [host addSubview:layer];
        [layer addSubview:content];
        NSLayoutConstraint *width = mode == 4 ?
                [NSLayoutConstraint constraintWithItem:content attribute:NSLayoutAttributeWidth
                        relatedBy:NSLayoutRelationEqual toItem:content
                        attribute:NSLayoutAttributeHeight multiplier:2 constant:0] :
                [content.widthAnchor constraintGreaterThanOrEqualToConstant:320];
        NSLayoutConstraint *height = [content.heightAnchor constraintGreaterThanOrEqualToConstant:240];
        width.active = YES;
        height.active = YES;
        NSLayoutConstraint *external = nil;
        if (mode == 5) {
            external = [content.leadingAnchor constraintEqualToAnchor:root.leadingAnchor];
            [root addConstraint:external];
        }
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,981,943)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setContentView:root];
        root.translatesAutoresizingMaskIntoConstraints = NO;
        // Query a clean zero-frame component snapshot. Window attachment may
        // resize its content view and propagate legacy spring offsets.
        [root setFrame:NSZeroRect];
        [host setFrame:NSZeroRect];
        [layer setFrame:NSZeroRect];
        [content setFrame:NSZeroRect];
        require(!window.visible,mode,"native window remains unshown");
        NSArray *views = @[root,host,layer,content];
        NSMutableArray *frames = [NSMutableArray array];
        for (NSView *view in views) [frames addObject:[NSValue valueWithRect:view.frame]];
        NSSize expectedHost = mode == 7 ? NSZeroSize :
                (mode == 4 ? NSMakeSize(480,240) : NSMakeSize(320,240));
        for (unsigned query = 0; query != (mode >= 6 ? 4 : 2); ++query) {
            NSSize result = [[views objectAtIndex:query] fittingSize];
            NSSize expected = query == 0 ? rootSizes[mode] :
                    (query == 1 ? expectedHost : NSMakeSize(320,240));
            require(NSEqualSizes(result,expected),mode,
                    query ? "host fitting dimension scope" : "root fitting dimension scope");
            for (NSUInteger index = 0; index != views.count; ++index)
                require(NSEqualRects([[views objectAtIndex:index] frame],
                        [[frames objectAtIndex:index] rectValue]),mode,"all frame query purity");
            require(width.active && height.active && width.priority == 1000 && height.priority == 1000 &&
                    [content.constraints containsObject:width] && [content.constraints containsObject:height],
                    mode,"authored required content constraints preserved");
            require(height.constant == 240 && height.relation == 1 &&
                    (mode == 4 ? (width.relation == 0 && width.multiplier == 2 && width.constant == 0) :
                    (width.relation == 1 && width.constant == 320)),mode,"authored constraint metadata preserved");
            if (external)
                require(external.active && external.priority == 1000 &&
                        [root.constraints containsObject:external],mode,"external leading row preserved");
        }
        printf("CASE mode=%u mask=%lu root=%g,%g host=%g,%g\n",mode,
                (unsigned long)masks[mode],rootSizes[mode].width,rootSizes[mode].height,
                expectedHost.width,expectedHost.height);
        [content release];
        [layer release];
        [host release];
        [root release];
        [window release];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (unsigned mode = 0; mode != 8; ++mode) run(mode);
        puts("PASS fitting mask dimension scope 8 cases");
    }
    return 0;
}
