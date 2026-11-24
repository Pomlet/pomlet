#include <Security/Security.h>
#include <stdio.h>

int main(void) {
    CFBundleRef security = CFBundleGetBundleWithIdentifier(CFSTR("com.apple.security"));
    CFURLRef plugins = security ? CFBundleCopyBuiltInPlugInsURL(security) : NULL;
    CFURLRef parser = plugins ? CFURLCreateCopyAppendingPathComponent(NULL, plugins, CFSTR("csparser.bundle"), true) : NULL;
    CFBundleRef bundle = parser ? CFBundleCreate(NULL, parser) : NULL;
    CFErrorRef loadError = NULL;
    int loaded = bundle && CFBundleLoadExecutableAndReturnError(bundle, &loadError);
    printf("SECURITY PARSER framework=%d plugins=%d bundle=%d loaded=%d error=%ld symbol=%d\n",
        security != NULL, plugins != NULL, bundle != NULL, loaded,
        loadError ? (long)CFErrorGetCode(loadError) : 0,
        loaded && CFBundleGetFunctionPointerForName(bundle, CFSTR("findAntlrPlugin")) != NULL);
    if (loadError) CFRelease(loadError);
    if (bundle) CFRelease(bundle);
    if (parser) CFRelease(parser);
    if (plugins) CFRelease(plugins);

    const CFStringRef requirements[] = {
        CFSTR("anchor apple"),
        CFSTR("anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.9]"),
        CFSTR("anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13] or anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.1] and certificate leaf[field.1.2.840.113635.100.6.1.12] or anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.1] and certificate leaf[field.1.2.840.113635.100.6.1.7]"),
        CFSTR("anchor and invalid syntax")
    };
    int passed = 1;
    for (unsigned i = 0; i < sizeof(requirements) / sizeof(requirements[0]); i++) {
        SecRequirementRef requirement = NULL;
        OSStatus status = SecRequirementCreateWithString(requirements[i], 0, &requirement);
        int accepted = status == errSecSuccess && requirement != NULL;
        int expected = i < 3;
        printf("SECURITY REQUIREMENT index=%u status=%d accepted=%d expected=%d\n", i, (int)status, accepted, expected);
        if (requirement) CFRelease(requirement);
        passed &= accepted == expected;
    }
    return passed ? 0 : 1;
}
