#import <Foundation/Foundation.h>
#include <stdio.h>

@interface FixtureInputStream : NSInputStream {
    NSUInteger _offset;
    NSStreamStatus _status;
    BOOL _fail;
}
- (id)initWithFailure:(BOOL)fail;
@end

@implementation FixtureInputStream
- (id)initWithFailure:(BOOL)fail
{
    self = [super init];
    if (self) {
        _fail = fail;
    }
    return self;
}

- (void)open { _status = NSStreamStatusOpen; }
- (void)close { _status = NSStreamStatusClosed; }
- (NSStreamStatus)streamStatus { return _status; }
- (BOOL)hasBytesAvailable { return _status == NSStreamStatusOpen; }
- (BOOL)getBuffer:(uint8_t **)buffer length:(NSUInteger *)length
{
    *buffer = NULL;
    *length = 0;
    return NO;
}

- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length
{
    if (_offset < 2 && length > 0) {
        buffer[0] = "{}"[_offset++];
        return 1;
    }

    _status = _fail ? NSStreamStatusError : NSStreamStatusAtEnd;
    return _fail ? -1 : 0;
}

- (NSError *)streamError
{
    return _status == NSStreamStatusError ?
        [NSError errorWithDomain:@"JSONFixtureStream" code:17 userInfo:nil] : nil;
}
@end

static BOOL checkReadFailure(BOOL fail)
{
    FixtureInputStream *input = [[FixtureInputStream alloc] initWithFailure:fail];
    [input open];
    NSError *error = nil;
    id object = [NSJSONSerialization JSONObjectWithStream:input options:0 error:&error];
    BOOL valid = fail ? object == nil && error.code == 17 &&
        [error.domain isEqual:@"JSONFixtureStream"] :
        [object isKindOfClass:[NSDictionary class]] && error == nil;
    printf("JSON CHUNKED fail=%d object=%d error=%ld pass=%d\n",
        fail, object != nil, (long)error.code, valid);
    [input close];
    [input release];
    return valid;
}

static BOOL check(NSString *text, BOOL stream, BOOL success)
{
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    NSError *error = nil;
    id object;
    if (stream) {
        NSInputStream *input = [NSInputStream inputStreamWithData:data];
        [input open];
        object = [NSJSONSerialization JSONObjectWithStream:input options:0 error:&error];
        [input close];
    } else {
        object = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    }

    BOOL valid = success ? [object isKindOfClass:[NSDictionary class]] :
                          object == nil && error != nil && [error.domain isEqual:NSCocoaErrorDomain];
    printf("JSON FAILURE stream=%d expectedSuccess=%d result=%d error=%ld pass=%d\n",
           stream, success, object != nil, (long)error.code, valid);
    return valid;
}

int main(void)
{
    @autoreleasepool {
        BOOL valid = YES;
        for (unsigned stream = 0; stream < 2; ++stream) {
            valid = check(@"{}", stream, YES) && valid;
            valid = check(@"{", stream, NO) && valid;
            valid = check(@"", stream, NO) && valid;
        }
        valid = checkReadFailure(NO) && valid;
        valid = checkReadFailure(YES) && valid;
        return valid ? 0 : 1;
    }
}
