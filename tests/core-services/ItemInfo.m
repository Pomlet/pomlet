#import <CoreServices/CoreServices.h>
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static void check(BOOL ok, const char *why) {
    if (!ok) {
        fprintf(stderr, "FAIL %s\n", why);
        exit(1);
    }
}
int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSString *base =
        [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:base withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *path = [base stringByAppendingPathComponent:@"file.txt"];
    [@"x" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    LSItemInfoRecord info;
    NSURL *url = [NSURL fileURLWithPath:path];
    check(LSCopyItemInfoForURL((CFURLRef)url, kLSRequestExtension, &info) == noErr,
          "existing item");
    check(info.flags == 0 && [(NSString *)info.extension isEqualToString:@"txt"],
          "only requested extension, owned string");
    CFRelease(info.extension);
    check(LSCopyItemInfoForURL((CFURLRef)url, kLSRequestBasicFlagsOnly, &info) == noErr &&
              info.extension == NULL && info.flags == kLSItemInfoIsPlainFile,
          "requested regular flag");
    NSURL *directory = [NSURL fileURLWithPath:base isDirectory:NO];
    check(LSCopyItemInfoForURL((CFURLRef)directory, kLSRequestAllInfo, &info) == noErr &&
              (info.flags & kLSItemInfoIsContainer),
          "actual directory independent of URL hint");
    if (info.extension)
        CFRelease(info.extension);
    NSString *linkPath = [base stringByAppendingPathComponent:@".link"];
    symlink([path fileSystemRepresentation], [linkPath fileSystemRepresentation]);
    check(LSCopyItemInfoForURL((CFURLRef)[NSURL fileURLWithPath:linkPath], kLSRequestBasicFlagsOnly,
                               &info) == noErr &&
              (info.flags & kLSItemInfoIsSymlink) && (info.flags & kLSItemInfoIsInvisible),
          "actual symlink and hidden flag");
    memset(&info, 0xff, sizeof info);
    check(
        LSCopyItemInfoForURL(
            (CFURLRef)[NSURL fileURLWithPath:[base stringByAppendingPathComponent:@"missing.txt"]],
            kLSRequestAllInfo, &info) == fnfErr &&
            !info.extension && !info.flags,
        "missing rejects and clears output");
    check(LSCopyItemInfoForURL((CFURLRef)[NSURL URLWithString:@"https://example.invalid/file.txt"],
                               kLSRequestAllInfo, &info) == paramErr,
          "nonfile URL");
    check(LSCopyItemInfoForURL(NULL, kLSRequestAllInfo, &info) == paramErr, "NULL URL");
    CFStringRef known =
        UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension, CFSTR("txt"), NULL);
    check(known && CFEqual(known, CFSTR("public.plain-text")),
          "known database identifier retained");
    CFStringRef tag = UTTypeCopyPreferredTagWithClass(known, kUTTagClassFilenameExtension);
    check(tag && CFEqual(tag, CFSTR("txt")), "known reverse tag query");
    CFRelease(tag);
    CFRelease(known);
    check(UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension,
                                                CFSTR("pomlet-unknown-809"), NULL) == NULL,
          "unknown identifier not fabricated");
    check(UTTypeCreatePreferredIdentifierForTag(NULL, CFSTR("txt"), NULL) == NULL,
          "NULL tag class");
    check(LSCopyApplicationURLsForURL(NULL, kLSRolesAll) == NULL, "NULL application URL");
    check(LSCopyApplicationURLsForBundleIdentifier(NULL, NULL) == NULL,
          "optional error pointer NULL");
    CFErrorRef error = (CFErrorRef)url;
    check(LSCopyApplicationURLsForBundleIdentifier(NULL, &error) == NULL && error &&
              CFErrorGetCode(error) == paramErr,
          "owned error for NULL bundle");
    CFRelease(error);
    error = (CFErrorRef)url;
    check(LSCopyApplicationURLsForBundleIdentifier(CFSTR("org.pomlet.missing809"), &error) == NULL &&
              error && CFErrorGetCode(error) == kLSApplicationNotFoundErr,
          "owned nohandler error");
    CFRelease(error);
    check(LSCopyApplicationURLsForBundleIdentifier(CFSTR("org.pomlet.missing809"), NULL) == NULL,
          "nohandler optional error pointer");
    LSLaunchURLSpec spec = {0};
    CFURLRef launched = (CFURLRef)url;
    check(LSOpenFromURLSpec(NULL, &launched) == paramErr && launched == NULL,
          "NULL launch spec clears output");
    check(LSOpenFromURLSpec(&spec, &launched) == paramErr && launched == NULL, "empty launch spec");
    spec.itemURLs = (CFArrayRef)CFSTR("wrong");
    check(LSOpenFromURLSpec(&spec, &launched) == paramErr, "wrong item container");
    const void *items[] = {CFSTR("wrong")};
    CFArrayRef invalid = CFArrayCreate(NULL, items, 1, &kCFTypeArrayCallBacks);
    spec.itemURLs = invalid;
    check(LSOpenFromURLSpec(&spec, &launched) == paramErr, "wrong item element");
    CFRelease(invalid);
    const void *relativeItems[] = {(CFURLRef)[NSURL URLWithString:@"relative/path"]};
    spec.itemURLs = CFArrayCreate(NULL, relativeItems, 1, &kCFTypeArrayCallBacks);
    check(LSOpenFromURLSpec(&spec, &launched) == kLSApplicationNotFoundErr,
          "URL without scheme fails safely");
    CFRelease(spec.itemURLs);
    memset(&info, 0xff, sizeof info);
    check(LSCopyItemInfoForRef(NULL, kLSRequestAllInfo, &info) == paramErr && !info.extension &&
              !info.flags,
          "NULL FSRef clears output");
    [fm removeItemAtPath:base error:NULL];
    [pool drain];
    puts("PASS request fields, actual file kind, symlink, missing output, nonfile, truthful "
         "unknown UTI");
    return 0;
}
