#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSISO8601DateFormatter *formatter = [[[NSISO8601DateFormatter alloc] init] autorelease];
        NSDate *epoch = [NSDate dateWithTimeIntervalSince1970:0];
        formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        NSString *stamp = [formatter stringFromDate:epoch];
        if (![stamp isEqualToString:@"1970-01-01T00:00:00.000Z"]) {
            puts("ISO8601 telemetry timestamp=0");
            return 1;
        }
        NSDictionary *event = @{@"step_id": @"owned-fixture", @"ts": stamp};
        assert(event.count == 2);
        formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:19800];
        assert([[formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:0.125]]
            isEqualToString:@"1970-01-01T05:30:00.125+05:30"]);
        NSDate *parsed = [formatter dateFromString:@"1970-01-01T05:30:00.125+05:30"];
        assert(parsed && fabs(parsed.timeIntervalSince1970 - 0.125) < 0.001);
        assert([formatter dateFromString:@"not-a-date"] == nil);
        NSISO8601DateFormatter *copy = [[formatter copy] autorelease];
        formatter.formatOptions = NSISO8601DateFormatWithFullDate;
        assert([[formatter stringFromDate:epoch] isEqualToString:@"1970-01-01"]);
        assert([[copy stringFromDate:epoch] isEqualToString:@"1970-01-01T05:30:00.000+05:30"]);
        formatter.timeZone = nil;
        formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime;
        assert([[formatter stringFromDate:epoch] isEqualToString:@"1970-01-01T00:00:00Z"]);
        puts("ISO8601 telemetry timestamp=1 dictionary=1 fractionalRoundTrip=1 timezone=1 options=1 copy=1");
    }
    return 0;
}
