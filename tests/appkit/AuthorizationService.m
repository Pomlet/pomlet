#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
    alarm(20);
    setbuf(stdout, NULL);
    @autoreleasepool {
        AuthorizationRef authorization = NULL;
        OSStatus status = AuthorizationCreate(NULL, NULL, kAuthorizationFlagDefaults, &authorization);
        printf("Authorization create status=%d available=%d\n", (int)status, authorization != NULL);
        if (status != errAuthorizationSuccess || !authorization) return 2;

        // Read an existing public deny rule; never modify policy or request user credentials.
        const char *name = "config.config.";
        CFDictionaryRef definition = NULL;
        status = AuthorizationRightGet(name, &definition);
        CFTypeRef ruleClass = definition ? CFDictionaryGetValue(definition, CFSTR("class")) : NULL;
        BOOL deniedRule = status == errAuthorizationSuccess && ruleClass && CFEqual(ruleClass, CFSTR("deny"));
        printf("Authorization deny policy status=%d matched=%d\n", (int)status, deniedRule);
        if (definition) CFRelease(definition);

        AuthorizationItem item = {name, 0, NULL, 0};
        AuthorizationRights request = {1, &item};
        AuthorizationRights *granted = NULL;
        status = AuthorizationCopyRights(authorization, &request, NULL,
            kAuthorizationFlagExtendRights, &granted);
        BOOL enforced = deniedRule && status == errAuthorizationDenied &&
            (!granted || granted->count == 0);
        printf("Authorization deny enforcement status=%d enforced=%d\n", (int)status, enforced);
        if (granted) AuthorizationFreeItemSet(granted);
        OSStatus freed = AuthorizationFree(authorization, kAuthorizationFlagDestroyRights);
        printf("Authorization free status=%d\n", (int)freed);
        return enforced && freed == errAuthorizationSuccess ? 0 : 2;
    }
}
