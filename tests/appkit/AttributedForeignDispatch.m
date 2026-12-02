#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>

static void check(BOOL value, NSString *reason) {
    if (!value) {
        fprintf(stderr, "FOREIGN ATTRIBUTES FAIL: %s\n", [reason UTF8String]);
        abort();
    }
}
static id attribute(NSTextStorage *storage, NSUInteger index, NSString *key) {
    return [[storage attributesAtIndex:index effectiveRange:NULL] objectForKey:key];
}

int main(void) {
    @autoreleasepool {
        NSTextStorage *storage = [[NSTextStorage alloc] initWithString:@"abcdef" attributes:@{@"PomletOld":@"old"}];
        fprintf(stderr, "foreign receiver class: %s\n", object_getClassName(storage));
        [storage setAttributes:nil range:NSMakeRange(2,2)];
        check(attribute(storage,2,@"PomletOld") == nil, @"direct ObjC nil setter removes previous keys");
        fprintf(stderr, "direct ObjC nil clear PASS\n");
        [storage setAttributes:@{@"PomletOld":@"old"} range:NSMakeRange(2,2)];
        CFAttributedStringSetAttributes((CFMutableAttributedStringRef)storage, CFRangeMake(2,2), (CFDictionaryRef)@{@"PomletNew":@"new"}, true);
        fprintf(stderr, "clearTRUE old=%s new=%s\n", [attribute(storage,2,@"PomletOld") UTF8String], [attribute(storage,2,@"PomletNew") UTF8String]);
        check(attribute(storage,2,@"PomletOld") == nil, @"clear TRUE nonnil removes previous keys");
        check([attribute(storage,2,@"PomletNew") isEqual:@"new"], @"clear TRUE nonnil installs replacement");
        check([attribute(storage,1,@"PomletOld") isEqual:@"old"] && [attribute(storage,4,@"PomletOld") isEqual:@"old"], @"clear preserves outside range");
        CFAttributedStringSetAttributes((CFMutableAttributedStringRef)storage, CFRangeMake(2,2), (CFDictionaryRef)@{@"PomletMerge":@"merged"}, false);
        check([attribute(storage,2,@"PomletNew") isEqual:@"new"] && [attribute(storage,2,@"PomletMerge") isEqual:@"merged"], @"clear FALSE merges nonnil attributes");
        CFAttributedStringSetAttributes((CFMutableAttributedStringRef)storage, CFRangeMake(2,2), NULL, true);
        check(attribute(storage,2,@"PomletNew") == nil && attribute(storage,2,@"PomletMerge") == nil, @"clear TRUE nil removes all user keys");
        check([attribute(storage,1,@"PomletOld") isEqual:@"old"] && [attribute(storage,4,@"PomletOld") isEqual:@"old"], @"nil clear preserves outside range");
        check([storage.string isEqual:@"abcdef"], @"foreign CF setter preserves string");
        CFAttributedStringSetAttributes((CFMutableAttributedStringRef)storage, CFRangeMake(0,0), NULL, true);
        check([attribute(storage,0,@"PomletOld") isEqual:@"old"], @"zero foreign nil clear changes nothing");
        [storage release];
        fprintf(stderr, "ATTRIBUTED FOREIGN DISPATCH PASS\n");
    }
    return 0;
}
