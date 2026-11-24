#import <AppKit/AppKit.h>
#if __has_include(<Foundation/NSLayoutConstraint.h>)
#import <Foundation/NSLayoutConstraint.h>
#endif
#include <stdio.h>
#include <string.h>

// Exercise the public keyed-decoding contract without requiring Darling to
// implement NSLayoutConstraint encoding just to test its existing decoder.
@interface ConstraintCoder : NSCoder {
    NSDictionary *_values;
}
- (id)initWithFirst:(NSView *)first second:(NSView *)second attribute:(NSInteger)attribute;
@end

@implementation ConstraintCoder
- (id)initWithFirst:(NSView *)first second:(NSView *)second attribute:(NSInteger)attribute {
    if ((self = [super init])) {
        NSMutableDictionary *values = [NSMutableDictionary dictionaryWithDictionary:@{
            @"NSFirstItem": first, @"NSFirstAttribute": @(attribute),
            @"NSFirstAttributeV2": @(attribute), @"NSSecondAttribute": @(attribute),
            @"NSSecondAttributeV2": @(attribute), @"NSMultiplier": @1,
            @"NSConstant": @0, @"NSRelation": @0, @"NSPriority": @1000
        }];
        if (second) [values setObject:second forKey:@"NSSecondItem"];
        _values = [values copy];
    }
    return self;
}
- (void)dealloc { [_values release]; [super dealloc]; }
- (BOOL)allowsKeyedCoding { return YES; }
- (BOOL)containsValueForKey:(NSString *)key { return [_values objectForKey:key] != nil; }
- (id)decodeObjectForKey:(NSString *)key { return [_values objectForKey:key]; }
- (NSInteger)decodeIntegerForKey:(NSString *)key { return [[_values objectForKey:key] integerValue]; }
- (int)decodeIntForKey:(NSString *)key { return [[_values objectForKey:key] intValue]; }
- (int32_t)decodeInt32ForKey:(NSString *)key { return [[_values objectForKey:key] intValue]; }
- (int64_t)decodeInt64ForKey:(NSString *)key { return [[_values objectForKey:key] longLongValue]; }
- (double)decodeDoubleForKey:(NSString *)key { return [[_values objectForKey:key] doubleValue]; }
- (float)decodeFloatForKey:(NSString *)key { return [[_values objectForKey:key] floatValue]; }
- (BOOL)decodeBoolForKey:(NSString *)key { return [[_values objectForKey:key] boolValue]; }
@end

static unsigned failures;
static void verifyConstraint(BOOL pass, const char *name) {
    printf("%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) ++failures;
}

static void decode(NSView *first, NSView *second, NSInteger attribute, const char *name) {
    ConstraintCoder *coder = [[ConstraintCoder alloc] initWithFirst:first second:second attribute:attribute];
    NSLayoutConstraint *constraint = (NSLayoutConstraint *)[(id<NSCoding>)[NSLayoutConstraint alloc] initWithCoder:coder];
    verifyConstraint([constraint firstItem] == first && [constraint secondItem] == second &&
        [constraint firstAttribute] == attribute &&
        [constraint secondAttribute] == (second ? attribute : 0) &&
        [constraint multiplier] == 1 && [constraint constant] == 0, name);
    [constraint release];
    [coder release];
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSView *first = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
        NSView *second = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)];
        NSLayoutConstraint *width = [NSLayoutConstraint constraintWithItem:first attribute:7
            relatedBy:0 toItem:nil attribute:7 multiplier:1 constant:100];
        verifyConstraint([width firstItem] == first && [width secondItem] == nil &&
            [width firstAttribute] == 7 && [width secondAttribute] == 0 &&
            [width multiplier] == 1 && [width constant] == 100, "width constructor normalizes missing second item");
        decode(first, nil, 7, "keyed width decoder normalizes missing second item");
        decode(first, nil, 9, "keyed center decoder normalizes missing second item");
        decode(first, second, 9, "keyed decoder preserves complete center pair");

        // This is a separate native control. Darwin throws for a new location
        // constant, but accepts the decoded historical form. This patch changes
        // only item/attribute normalization, not constructor validation policy.
        if (argc > 1 && strcmp(argv[1], "--probe-invalid-center") == 0) {
            @try {
                [NSLayoutConstraint constraintWithItem:first attribute:9 relatedBy:0
                    toItem:nil attribute:9 multiplier:1 constant:0];
                puts("CONTROL invalid-center constructor accepted (native throws)");
            } @catch (NSException *exception) {
                printf("CONTROL invalid-center constructor threw %s\n", [[exception name] UTF8String]);
            }
        }
        [second release];
        [first release];
    }
    return failures ? 21 : 0;
}
