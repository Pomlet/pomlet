#import <Foundation/Foundation.h>
#import <CoreServices/CoreServices.h>
#include <stdio.h>
#include <stdlib.h>

static void inspect(CFStringRef type, const char *label, int mode, int expectedResult) {
    CFErrorRef sentinel = CFErrorCreate(NULL, CFSTR("pomlet.test"), -777, NULL);
    CFErrorRef error = mode == 2 ? sentinel : NULL;
    CFURLRef result = LSCopyDefaultApplicationURLForContentType(type, kLSRolesAll,
                                                               mode == 0 ? NULL : &error);
    printf("%s mode=%d result=%d error=%d unchanged=%d code=%ld\n", label, mode,
           result != NULL, error != NULL, error == sentinel,
           error != NULL ? CFErrorGetCode(error) : 0L);
    int valid = (result != NULL) == expectedResult;
    if (mode != 0) {
        if (expectedResult)
            valid = valid && error == (mode == 2 ? sentinel : NULL);
        else
            valid = valid && error != NULL && error != sentinel &&
                    CFErrorGetCode(error) == kLSApplicationNotFoundErr;
    }
    if (!valid) {
        fprintf(stderr, "FAIL resolver error contract %s mode=%d\n", label, mode);
        exit(1);
    }
    if (result != NULL)
        CFRelease(result);
    if (error != NULL && error != sentinel)
        CFRelease(error);
    CFRelease(sentinel);
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        for (int mode = 0; mode < 3; mode++) {
            inspect(CFSTR("public.plain-text"), "known", mode, 1);
            inspect(CFSTR("org.pomlet.no-such-document-type"), "unknown", mode, 0);
        }
    }
    return 0;
}
