// System frameworks are bundles with an Info.plist: CFBundleGetBundleWithIdentifier finds a loaded
// one by its bundle identifier, and the bundle reports that identifier, its executable and the
// FMWK package type. Covers the QUIRK in cmake/darling_framework_info_plist.cmake: the
// identifiers of OpenGL, IOKit and AudioToolbox are not com.apple.<name>.
#include <AppKit/AppKit.h>
#include <AudioToolbox/AudioToolbox.h>
#include <CoreGraphics/CoreGraphics.h>
#include <IOKit/IOKitLib.h>
#include <OpenGL/gl.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>

static bool checkFramework(const char *identifier, const char *name) {
    CFStringRef identifierString = CFStringCreateWithCString(NULL, identifier, kCFStringEncodingUTF8);
    CFBundleRef bundle = CFBundleGetBundleWithIdentifier(identifierString);
    if (!bundle) {
        printf("%s: no bundle\n", identifier);
        CFRelease(identifierString);
        return false;
    }

    char path[1024] = {0};
    char expectedPath[1024];
    CFURLRef url = CFBundleCopyBundleURL(bundle);
    CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, sizeof(path));
    CFRelease(url);
    snprintf(expectedPath, sizeof(expectedPath), "/System/Library/Frameworks/%s.framework", name);

    CFStringRef reported = CFBundleGetIdentifier(bundle);
    CFStringRef executable = CFBundleGetValueForInfoDictionaryKey(bundle, kCFBundleExecutableKey);
    CFStringRef nameString = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
    UInt32 packageType = 0;
    UInt32 creator = 0;
    CFBundleGetPackageInfo(bundle, &packageType, &creator);

    bool pathMatches = strcmp(path, expectedPath) == 0;
    bool identifierMatches = reported && CFEqual(reported, identifierString);
    bool executableMatches = executable && CFEqual(executable, nameString);
    bool isFramework = packageType == 'FMWK';
    printf("%s: path=%s identifier=%d executable=%d framework=%d\n", identifier, path, identifierMatches,
           executableMatches, isFramework);

    CFRelease(nameString);
    CFRelease(identifierString);
    return pathMatches && identifierMatches && executableMatches && isFramework;
}

int main(void) {
    @autoreleasepool {
        bool passed = checkFramework("com.apple.opengl", "OpenGL");
        passed &= checkFramework("com.apple.framework.IOKit", "IOKit");
        passed &= checkFramework("com.apple.audio.toolbox.AudioToolbox", "AudioToolbox");
        passed &= checkFramework("com.apple.CoreGraphics", "CoreGraphics");
        passed &= checkFramework("com.apple.AppKit", "AppKit");

        // A library that resolves GL entry points through the framework's bundle gets the same
        // functions as an application that links them.
        CFBundleRef openGL = CFBundleGetBundleWithIdentifier(CFSTR("com.apple.opengl"));
        void *getString = openGL ? CFBundleGetFunctionPointerForName(openGL, CFSTR("glGetString")) : NULL;
        bool sameFunction = getString == (void *)glGetString;
        printf("glGetString through the bundle: found=%d same=%d\n", getString != NULL, sameFunction);
        passed &= sameFunction;

        bool missing = CFBundleGetBundleWithIdentifier(CFSTR("org.example.not-a-bundle")) == NULL;
        printf("unknown identifier: missing=%d\n", missing);
        passed &= missing;

        return passed ? 0 : 1;
    }
}
