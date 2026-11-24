#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <string.h>

static BOOL checkBuffer(CFIndex limit, BOOL consumePrefix)
{
    const UInt8 bytes[] = "abcdef";
    CFReadStreamRef stream = CFReadStreamCreateWithBytesNoCopy(NULL, bytes, 6, kCFAllocatorNull);
    BOOL valid = CFReadStreamOpen(stream);
    NSUInteger offset = 0;
    if (consumePrefix) {
        UInt8 prefix[2];
        valid = valid && CFReadStreamRead(stream, prefix, sizeof(prefix)) == 2 &&
            memcmp(prefix, bytes, sizeof(prefix)) == 0;
        offset = 2;
    }

    CFIndex count = -1;
    const UInt8 *buffer = CFReadStreamGetBuffer(stream, limit, &count);
    CFIndex expected = limit > 0 && limit < 6 - offset ? limit : 6 - offset;
    valid = valid && buffer != NULL && count == expected &&
        memcmp(buffer, bytes + offset, expected) == 0;

    UInt8 tail[6];
    CFIndex remaining = 6 - offset - expected;
    valid = valid && CFReadStreamRead(stream, tail, sizeof(tail)) == remaining &&
        memcmp(tail, bytes + offset + expected, remaining) == 0 &&
        CFReadStreamGetStatus(stream) == kCFStreamStatusAtEnd;
    count = -1;
    valid = valid && CFReadStreamGetBuffer(stream, 0, &count) == NULL && count == 0;
    printf("MEMORY STREAM limit=%ld prefix=%d count=%ld pass=%d\n",
        (long)limit, consumePrefix, (long)expected, valid);
    CFReadStreamClose(stream);
    CFRelease(stream);
    return valid;
}

int main(void)
{
    @autoreleasepool {
        BOOL valid = YES;
        const CFIndex limits[] = {0, -1, 1, 20};
        for (NSUInteger i = 0; i < sizeof(limits) / sizeof(limits[0]); ++i) {
            valid = checkBuffer(limits[i], NO) && valid;
            valid = checkBuffer(limits[i], YES) && valid;
        }

        NSInputStream *stream = [NSInputStream inputStreamWithData:
            [@"{\"value\":42}" dataUsingEncoding:NSUTF8StringEncoding]];
        [stream open];
        NSError *error = nil;
        id object = [NSJSONSerialization JSONObjectWithStream:stream options:0 error:&error];
        BOOL jsonValid = [object isKindOfClass:[NSDictionary class]] &&
            [[object objectForKey:@"value"] intValue] == 42 && error == nil;
        printf("MEMORY STREAM JSON pass=%d error=%ld\n", jsonValid, (long)error.code);
        [stream close];
        return valid && jsonValid ? 0 : 1;
    }
}
