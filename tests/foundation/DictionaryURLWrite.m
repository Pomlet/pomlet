#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    @autoreleasepool {
        char directory[] = "/tmp/pomlet-dictionary-write.XXXXXX";
        assert(mkdtemp(directory));
        NSString *path = [NSString stringWithUTF8String:directory];
        NSURL *url = [NSURL fileURLWithPath:[path stringByAppendingPathComponent:@"metadata.plist"]];
        NSDictionary *dictionary = @{@"enabled": @YES, @"names": @[@"first", @"second"]};
        NSError *error = nil;

        assert([dictionary writeToURL:url error:&error]);
        NSData *original = [NSData dataWithContentsOfURL:url];
        NSString *xml = [[[NSString alloc] initWithData:original encoding:NSUTF8StringEncoding] autorelease];
        assert([xml hasPrefix:@"<?xml"]);
        assert([[NSDictionary dictionaryWithContentsOfURL:url] isEqual:dictionary]);

        NSDictionary *replacement = @{@"updated": @42};
        assert([replacement writeToURL:url error:NULL]);
        assert([[NSDictionary dictionaryWithContentsOfURL:url] isEqual:replacement]);
        original = [NSData dataWithContentsOfURL:url];

        NSObject *object = [[[NSObject alloc] init] autorelease];
        NSDictionary *invalid = @{@"invalid": object};
        error = nil;
        assert(![invalid writeToURL:url error:&error]);
        assert([error.domain isEqual:NSCocoaErrorDomain] && error.code == 3852);
        assert([[NSData dataWithContentsOfURL:url] isEqual:original]);
        assert(![invalid writeToURL:url error:NULL]);

        NSURL *missingParent = [NSURL fileURLWithPath:[path stringByAppendingPathComponent:@"missing/metadata.plist"]];
        error = nil;
        assert(![dictionary writeToURL:missingParent error:&error]);
        assert(error != nil);
        assert(![dictionary writeToURL:missingParent error:NULL]);

        assert([[NSFileManager defaultManager] removeItemAtPath:path error:NULL]);
        puts("DICTIONARY URL WRITE PASS xml, replacement, invalid values, filesystem errors");
    }
    return 0;
}
