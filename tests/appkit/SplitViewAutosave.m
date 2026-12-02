#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SPLIT AUTOSAVE FAIL %s\n", message);
        exit(22);
    }
}

static NSSplitView *makeSplit(BOOL vertical) {
    NSSplitView *split = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
    split.vertical = vertical;
    for (int i = 0; i < 2; i++) {
        NSView *pane = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 120)];
        [split addSubview:pane];
        [pane release];
    }
    [split adjustSubviews];
    return split;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        for (NSNumber *axis in @[@NO, @YES]) {
            NSString *name = [NSString stringWithFormat:@"org.pomlet.tests.split.%@",
                    [[NSProcessInfo processInfo] globallyUniqueString]];
            NSString *key = [@"NSSplitView Subview Frames " stringByAppendingString:name];
            NSSplitView *split = makeSplit(axis.boolValue);
            check([split respondsToSelector:@selector(setAutosaveName:)], "autosave API exists");
            check(split.autosaveName == nil, "default name is nil");
            NSMutableString *mutableName = [name mutableCopy];
            split.autosaveName = mutableName;
            [mutableName appendString:@"-changed"];
            [mutableName release];
            check([split.autosaveName isEqual:name], "name is copied");
            [split setPosition:110 ofDividerAtIndex:0];
            NSRect saved = [[split.subviews objectAtIndex:0] frame];
            check([[defaults objectForKey:key] count] == 2, "divider move saves both panes");
            NSSplitView *restored = makeSplit(axis.boolValue);
            restored.autosaveName = name;
            check(NSEqualRects([[restored.subviews objectAtIndex:0] frame], saved),
                    "setting name restores saved geometry");
            [restored release];

            restored = makeSplit(axis.boolValue);
            NSRect initial = [[restored.subviews objectAtIndex:0] frame];
            [restored release];
            restored = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
            restored.vertical = axis.boolValue;
            restored.autosaveName = name;
            for (int i = 0; i < 2; i++) {
                NSView *pane = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 120)];
                [restored addSubview:pane];
                [pane release];
            }
            [restored adjustSubviews];
            check(NSEqualRects([[restored.subviews objectAtIndex:0] frame], initial),
                    "setting name before adding panes does not defer restoration");
            [restored release];

            [[split.subviews objectAtIndex:0] setHidden:YES];
            [split adjustSubviews];
            restored = makeSplit(axis.boolValue);
            restored.autosaveName = name;
            check([[restored.subviews objectAtIndex:0] isHidden], "hidden pane is restored");
            [restored release];
            [defaults removeObjectForKey:key];
            split.autosaveName = @"";
            [split adjustSubviews];
            check([defaults objectForKey:key] == nil, "empty name disables saving");
            split.autosaveName = nil;
            check(split.autosaveName == nil, "name can be cleared");
            [split release];
        }
        puts("SPLIT AUTOSAVE PASS copy, geometry, hidden panes, disabled saving, both axes");
    }
    return 0;
}
