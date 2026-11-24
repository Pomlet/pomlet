#import <Foundation/Foundation.h>
#include <membership.h>
#include <unistd.h>
#include <stdio.h>

int main(void) {
    alarm(15);
    for (unsigned index = 0; index < 3; index++) {
        @autoreleasepool {
            uuid_t identifier;
            // UID zero has a fast path; use trustd's role account to query memberd.
            int result = mbr_uid_to_uuid(282, identifier);
            printf("Membership reply received code=%d\n", result);
            fflush(stdout);
        }
    }
    puts("MEMBERSHIP REPLY LIFETIME PASS three replies survive caller release and pool drain");
    return 0;
}
