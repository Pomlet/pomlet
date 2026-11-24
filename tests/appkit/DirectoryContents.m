#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSFileManager *manager = [NSFileManager defaultManager];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert([manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"child"]
                 withIntermediateDirectories:YES attributes:nil error:NULL]);
        for (NSString *name in @[@"plain", @".hidden", @"child/nested"]) {
            assert([manager createFileAtPath:[root stringByAppendingPathComponent:name]
                                   contents:[NSData data] attributes:nil]);
        }
        NSURL *url = [NSURL fileURLWithPath:root isDirectory:YES];
        for (NSUInteger options = 0; options <= NSDirectoryEnumerationSkipsHiddenFiles;
             options += NSDirectoryEnumerationSkipsHiddenFiles) {
            NSError *error = nil;
            NSArray *entries = [manager contentsOfDirectoryAtURL:url
                includingPropertiesForKeys:nil options:options error:&error];
            assert(entries != nil && error == nil);
            NSMutableSet *names = [NSMutableSet set];
            for (NSURL *entry in entries) {
                assert([entry isFileURL]);
                assert([[entry URLByDeletingLastPathComponent] isEqual:url]);
                [names addObject:entry.lastPathComponent];
            }
            NSSet *expected = [NSSet setWithArray:options ? @[@"child", @"plain"] :
                                                           @[@"child", @"plain", @".hidden"]];
            assert([names isEqualToSet:expected]);
        }
        assert([manager removeItemAtPath:root error:NULL]);
        puts("DIRECTORY CONTENTS PASS immediate-children+hidden-files");
    }
}
