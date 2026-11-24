#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

@interface PrimitiveInteger : NSNumber {
    long long _value;
}
- (id)initWithIntegerValue:(long long)value;
@end
@implementation PrimitiveInteger
- (id)initWithIntegerValue:(long long)value {
    self = [super init];
    if (self) _value = value;
    return self;
}
- (const char *)objCType { return @encode(long long); }
- (long long)longLongValue { return _value; }
- (long)longValue { return (long)_value; }
- (double)doubleValue { return (double)_value; }
- (unsigned long long)unsignedLongLongValue { return (unsigned long long)_value; }
@end

int main(void) {
    @autoreleasepool {
        const long long values[] = {-42, 0, 1, 42, 65536};
        for (NSUInteger i = 0; i < sizeof(values) / sizeof(values[0]); i++) {
            NSNumber *object = [[[PrimitiveInteger alloc] initWithIntegerValue:values[i]] autorelease];
            NSNumber *bridged = [NSNumber numberWithLongLong:values[i]];
            assert(object != nil && bridged != nil);
            NSComparisonResult result = [bridged compare:object];
            fprintf(stderr, "NUMBER OBJECT COMPARISON value=%lld result=%ld\n", values[i], (long)result);
            assert(result == NSOrderedSame && [object compare:bridged] == NSOrderedSame);
            assert([bridged isEqual:object] && [object isEqual:bridged]);
            assert([bridged isEqualTo:object] && [object isEqualTo:bridged]);
            assert(bridged.hash == object.hash);
            assert(([NSSet setWithArray:@[bridged, object]].count == 1));
            NSNumber *lower = [NSNumber numberWithLongLong:values[i] - 1];
            NSNumber *higher = [NSNumber numberWithLongLong:values[i] + 1];
            assert([lower compare:object] == NSOrderedAscending && [object compare:lower] == NSOrderedDescending);
            assert([higher compare:object] == NSOrderedDescending && [object compare:higher] == NSOrderedAscending);
        }
        puts("NUMBER OBJECT COMPARISON PASS symmetric numeric identity, ordering, hash and set membership");
    }
    return 0;
}
