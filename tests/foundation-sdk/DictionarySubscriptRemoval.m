#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

@interface OwnedDictionaryKey : NSObject <NSCopying>
@end

@implementation OwnedDictionaryKey
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "DICTIONARY SUBSCRIPT FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        for (id key in @[@"Owned key", [[[OwnedDictionaryKey alloc] init] autorelease]]) {
            NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
            dictionary[@"Unrelated key"] = @"Retained value";
            dictionary[key] = @"Owned value";
            check([dictionary count] == 2, "insertion");

            @try {
                dictionary[key] = nil;
                dictionary[key] = nil;
            } @catch (NSException *exception) {
                check(NO, "nil subscripting must remove without throwing");
            }
            check([dictionary objectForKey:key] == nil, "key removed");
            check([dictionary count] == 1, "unrelated entry preserved");

            BOOL raised = NO;
            id missingValue = nil;
            @try {
                [dictionary setObject:missingValue forKey:key];
            } @catch (NSException *exception) {
                raised = [exception.name isEqualToString:NSInvalidArgumentException];
            }
            check(raised, "direct nil insertion still rejected");
        }

        puts("DICTIONARY SUBSCRIPT PASS string and object keys, removal, nil rejection");
    }
    return 0;
}
