// Key view links are not retained, so a deallocated view leaves the loop. Views that
// named it as their next key view continue to its own next one, even when several views named it.
// Evidence: an application crashed in -[NSView _setWindow:] messaging a freed next key view.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static NSView *makeView(void) { return [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)]; }

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    NSView *first = makeView(), *middle = makeView(), *last = makeView(), *other = makeView();
    [first setNextKeyView:middle];
    [other setNextKeyView:middle];
    [middle setNextKeyView:last];
    assert([middle previousKeyView] == other);
    assert([last previousKeyView] == middle);

    [middle release];
    assert([first nextKeyView] == last);
    assert([other nextKeyView] == last);
    assert([last previousKeyView] == first || [last previousKeyView] == other);

    // Replacing a next key view forgets the old link; freeing the old view leaves the new one alone.
    NSView *replaced = makeView();
    [first setNextKeyView:replaced];
    [first setNextKeyView:other];
    [replaced release];
    assert([first nextKeyView] == other);

    // A view that is its referrer's next view in a two-view loop leaves no link to itself.
    NSView *a = makeView(), *b = makeView();
    [a setNextKeyView:b];
    [b setNextKeyView:a];
    [b release];
    assert([a nextKeyView] == nil);
    assert([a previousKeyView] == nil);

    // Releasing the rest touches no freed view.
    [last release];
    [first setNextKeyView:nil];
    [other release];
    [first release];
    [a release];

    printf("key view loop dealloc: passed\n");
    [pool drain];
    return 0;
}
