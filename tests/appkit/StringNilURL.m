#import <Foundation/Foundation.h>
#include <stdio.h>

// The NSString URL reading methods answer a nil URL with nil and NSCocoaErrorDomain
// NSFileReadUnsupportedSchemeError, without raising, also with a NULL error pointer (as observed
// on macOS 27.2.1).
static int check(const char *label, id string, NSError *error) {
    if (string != nil || ![[error domain] isEqualToString:NSCocoaErrorDomain]
        || [error code] != NSFileReadUnsupportedSchemeError) {
        fprintf(stderr, "NIL URL FAIL %s: %p %s %ld\n", label, (void *) string,
                [[error domain] UTF8String], (long) [error code]);
        return 1;
    }
    return 0;
}

int main(void) {
    @autoreleasepool {
        NSURL *url = nil;
        NSStringEncoding used = 0;
        NSError *error = nil;
        int failures = 0;

        @try {
            failures += check("encoding", [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error], error);
            error = nil;
            failures += check("used encoding", [NSString stringWithContentsOfURL:url usedEncoding:&used error:&error], error);
            error = nil;
            failures += check("mutable", [NSMutableString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error], error);
            error = nil;
            failures += check("init", [[NSString alloc] initWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error], error);

            if ([NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:NULL] != nil) {
                fprintf(stderr, "NIL URL FAIL NULL error pointer\n");
                failures++;
            }
        } @catch (NSException *exception) {
            fprintf(stderr, "NIL URL FAIL raised %s\n", [[exception reason] UTF8String]);
            return 1;
        }

        if (failures)
            return 1;
        puts("NIL URL PASS");
    }
    return 0;
}
