// A legacy WebView decodes from a keyed archive such as a nib. The archive
// keys FrameName, GroupName, Preferences and UseBackForwardList, and
// WebPreferences' Identifier and Values, are the ones open-source WebKit
// (WebKitLegacy, BSD license) reads and writes. Preferences with an identifier
// are one shared object, as -[WebPreferences initWithIdentifier:] documents.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <stdio.h>

// Write a web view's and its preferences' keys as an archive from macOS carries them.
@interface ArchivedPreferences : NSObject <NSCoding>
@end

@implementation ArchivedPreferences
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:@"FixtureArchived" forKey:@"Identifier"];
    [coder encodeObject:@{@"WebKitJavaEnabled": @NO} forKey:@"Values"];
}
@end

@interface ArchivedWebView : NSView
@end

@implementation ArchivedWebView
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:@"main" forKey:@"FrameName"];
    [coder encodeObject:@"Group" forKey:@"GroupName"];
    [coder encodeObject:[[[ArchivedPreferences alloc] init] autorelease] forKey:@"Preferences"];
    [coder encodeBool:NO forKey:@"UseBackForwardList"];
}
@end

static id roundTrip(NSView *root, BOOL asWebView) {
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initRequiringSecureCoding:NO] autorelease];
    if (asWebView) {
        [archiver setClassName:@"WebView" forClass:[ArchivedWebView class]];
        [archiver setClassName:@"WebPreferences" forClass:[ArchivedPreferences class]];
    }
    [archiver encodeObject:root forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingFromData:archiver.encodedData error:NULL] autorelease];
    unarchiver.requiresSecureCoding = NO;
    return [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        NSView *parent = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)] autorelease];
        ArchivedWebView *archived = [[[ArchivedWebView alloc] initWithFrame:NSMakeRect(5, 7, 300, 200)] autorelease];
        [parent addSubview:archived];
        NSView *decodedParent = roundTrip(parent, YES);
        WebView *fromNib = decodedParent.subviews.count == 1 ? decodedParent.subviews[0] : nil;
        BOOL nibClass = [fromNib isKindOfClass:[WebView class]] && [WebView isSubclassOfClass:[NSView class]];
        BOOL nibGeometry = nibClass && NSEqualRects(fromNib.frame, NSMakeRect(5, 7, 300, 200)) && fromNib.superview == decodedParent;
        WebPreferences *shared = [[[WebPreferences alloc] initWithIdentifier:@"FixtureArchived"] autorelease];
        BOOL nibSettings = nibClass && [fromNib.groupName isEqual:@"Group"] &&
            fromNib.preferences == shared && [shared.identifier isEqual:@"FixtureArchived"];

        WebView *view = [[[WebView alloc] initWithFrame:NSMakeRect(11, 17, 200, 120) frameName:@"main" groupName:@"Fixture"] autorelease];
        WebPreferences *preferences = [[[WebPreferences alloc] initWithIdentifier:@"FixtureLive"] autorelease];
        view.preferences = preferences;
        NSUInteger subviews = view.subviews.count;
        WebView *copy = roundTrip(view, NO);
        BOOL roundTripped = [copy isKindOfClass:[WebView class]] && NSEqualRects(copy.frame, NSMakeRect(11, 17, 200, 120)) &&
            [copy.groupName isEqual:@"Fixture"] && copy.preferences == preferences &&
            copy.subviews.count == subviews && view.subviews.count == subviews;

        printf("WebView coding: nibClass=%d nibGeometry=%d nibSettings=%d roundTripped=%d\n",
               nibClass, nibGeometry, nibSettings, roundTripped);
        return nibClass && nibGeometry && nibSettings && roundTripped ? 0 : 2;
    }
}
