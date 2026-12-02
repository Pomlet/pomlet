#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>
#include <string.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// These objects describe the caller and a new in-memory ACL. No keychain is
// opened, searched or modified, and no credential data is requested.
int main(int argc, char **argv)
{
    BOOL word = argc == 2 && strcmp(argv[1], "--word") == 0;
    if (argc != 1 && !word) return 2;
    @autoreleasepool {
        SecTrustedApplicationRef application = NULL;
        const char *path = word ?
            "/Applications/Microsoft Word 16.113.4.app/Contents/MacOS/Microsoft Word" : NULL;
        OSStatus trustedStatus = SecTrustedApplicationCreateFromPath(path, &application);
        printf("SECURITY ACCESS wordTarget=%d trustedStatus=%d trustedPresent=%d\n",
            word, (int)trustedStatus, application != NULL);
        if (trustedStatus != errSecSuccess || !application)
            return 1;

        const void *values[] = {application};
        CFArrayRef applications = CFArrayCreate(NULL, values, 1, &kCFTypeArrayCallBacks);
        SecAccessRef access = NULL;
        OSStatus createStatus = SecAccessCreate(CFSTR("Pomlet owned access fixture"), applications, &access);
        printf("SECURITY ACCESS createStatus=%d accessPresent=%d\n",
            (int)createStatus, access != NULL);
        BOOL passed = createStatus == errSecSuccess && access;
        if (passed) {
            CFArrayRef acls = SecAccessCopyMatchingACLList(access, kSecACLAuthorizationDecrypt);
            CFIndex count = acls ? CFArrayGetCount(acls) : 0;
            passed = count > 0;
            for (CFIndex index = 0; index < count; ++index) {
                SecACLRef acl = (SecACLRef)CFArrayGetValueAtIndex(acls, index);
                CFArrayRef oldApplications = NULL;
                CFStringRef description = NULL;
                SecKeychainPromptSelector selector = {0};
                OSStatus readStatus = SecACLCopyContents(acl, &oldApplications, &description, &selector);
                OSStatus writeStatus = readStatus == errSecSuccess ?
                    SecACLSetContents(acl, applications, description, selector) : readStatus;
                passed &= readStatus == errSecSuccess && writeStatus == errSecSuccess &&
                    oldApplications && CFArrayGetCount(oldApplications) == 1;
                printf("SECURITY ACCESS aclReadStatus=%d aclWriteStatus=%d\n",
                    (int)readStatus, (int)writeStatus);
                if (oldApplications) CFRelease(oldApplications);
                if (description) CFRelease(description);
            }
            printf("SECURITY ACCESS decryptACLCount=%ld\n", (long)count);
            if (acls) CFRelease(acls);
        }
        if (access) CFRelease(access);
        CFRelease(applications);
        CFRelease(application);
        return passed ? 0 : 1;
    }
}
