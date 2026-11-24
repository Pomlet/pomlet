#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
int main(void) {@autoreleasepool {
    [NSApplication sharedApplication];
    NSTextView *view=[[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,180,60)] autorelease];
    NSDictionary *defaults=view.linkTextAttributes;
    assert(defaults[NSForegroundColorAttributeName]!=nil);
    assert([defaults[NSUnderlineStyleAttributeName] integerValue]==NSUnderlineStyleSingle);
    assert([defaults[NSCursorAttributeName] isKindOfClass:[NSCursor class]]);
    view.string=@"Policy link";
    NSAttributedString *before=[[[NSAttributedString alloc] initWithAttributedString:view.textStorage] autorelease];
    NSMutableDictionary *custom=[NSMutableDictionary dictionaryWithDictionary:@{
        NSForegroundColorAttributeName:[NSColor redColor],
        NSUnderlineStyleAttributeName:@0}];
    view.linkTextAttributes=custom;
    [custom setObject:@2 forKey:NSUnderlineStyleAttributeName];
    assert([view.linkTextAttributes[NSUnderlineStyleAttributeName] integerValue]==0);
    assert([[view.textStorage string] isEqualToString:before.string]);
    NSAttributedString *after=[[[NSAttributedString alloc] initWithAttributedString:view.textStorage] autorelease];
    assert([after isEqualToAttributedString:before]);
    view.linkTextAttributes=@{};
    assert(view.linkTextAttributes!=nil && view.linkTextAttributes.count==0);
    view.linkTextAttributes=nil;
    printf("nil link attributes=%d\n",view.linkTextAttributes==nil);
    assert(view.linkTextAttributes==nil);
    puts("PASS default and copied link attributes preserve text storage and support clearing");
}}
