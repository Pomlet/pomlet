#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 2)
            return 2;

        NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        SecCertificateRef certificate = data ? SecCertificateCreateWithData(NULL, (CFDataRef)data) : NULL;
        if (!certificate)
            return 3;

        SecPolicyRef policy = SecPolicyCreateBasicX509();
        if (!policy) {
            CFRelease(certificate);
            return 4;
        }

        SecTrustRef trust = NULL;
        OSStatus status = SecTrustCreateWithCertificates(certificate, policy, &trust);
        if (status == errSecSuccess && trust) {
            SecTrustResultType result = kSecTrustResultInvalid;
            alarm(8);
            // Exercise the synchronous API used by this runtime's CoreTLS bridge.
            status = SecTrustEvaluate(trust, &result);
            alarm(0);
            BOOL rejected = result == kSecTrustResultDeny || result == kSecTrustResultRecoverableTrustFailure || result == kSecTrustResultFatalTrustFailure;
            printf("UNTRUSTED CERTIFICATE status=%d result=%u rejected=%d\n", (int)status, (unsigned)result, rejected);
            CFRelease(trust);
            CFRelease(policy);
            CFRelease(certificate);
            return status == errSecSuccess && rejected ? 0 : 1;
        }

        printf("UNTRUSTED CERTIFICATE creation failed status=%d\n", (int)status);
        CFRelease(policy);
        CFRelease(certificate);
        return 4;
    }
}
