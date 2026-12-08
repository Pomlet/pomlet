// Guest test: bundles CFBundleCreate puts in the bundle tables stay alive after the
// caller releases them, as CFBundleGetBundleWithIdentifier hands them out unretained.
// Apps cache the pointer from a released, autoreleased CFBundleCreate result.
#include <CoreFoundation/CoreFoundation.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

int main(void)
{
    char path[256];
    snprintf(path, sizeof path, "%s/bundle-alive-XXXXXX", getenv("HOME"));
    assert(mkdtemp(path) != NULL);

    char contents[256], plist[256];
    snprintf(contents, sizeof contents, "%s/Kept.framework/Resources", path);
    snprintf(plist, sizeof plist, "%s/Info.plist", contents);
    char framework[256];
    snprintf(framework, sizeof framework, "%s/Kept.framework", path);
    assert(mkdir(framework, 0755) == 0 && mkdir(contents, 0755) == 0);

    FILE *file = fopen(plist, "w");
    assert(file != NULL);
    fputs("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict>"
          "<key>CFBundleIdentifier</key><string>org.pomlet.test.kept</string>"
          "<key>CFBundlePackageType</key><string>FMWK</string></dict></plist>\n", file);
    fclose(file);

    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)framework, strlen(framework), true);
    CFBundleRef bundle = CFBundleCreate(NULL, url);
    assert(bundle != NULL);
    CFRelease(bundle);

    assert(CFBundleGetBundleWithIdentifier(CFSTR("org.pomlet.test.kept")) == bundle);
    assert(CFBundleCreate(NULL, url) == bundle);
    CFRelease(bundle);

    CFStringRef value = CFBundleCopyLocalizedString(bundle, CFSTR("missing"), CFSTR("fallback"), CFSTR("Table"));
    assert(value != NULL && CFEqual(value, CFSTR("fallback")));

    CFRelease(value);
    CFRelease(url);
    printf("Created bundles stay alive: PASS\n");
    return 0;
}
