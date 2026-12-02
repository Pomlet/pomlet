/* Opt-in WebKit selector diagnostics, shared by the web view and the native backend. */
#ifndef WK_NATIVE_DIAGNOSTICS_H
#define WK_NATIVE_DIAGNOSTICS_H
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#import <Foundation/Foundation.h>

/* Opt-in stub diagnostics contain code identifiers only, never arguments. */
static __attribute__((unused)) void WKNativeLogIdentifier(id receiver, SEL selector, unsigned *records) {
    const char *path = getenv("DARLING_WEBVIEW_SELECTOR_LOG");
    if (!path)
        return;
    if (__sync_fetch_and_add(records, 1) >= 64)
        return;
    const char *name = [NSStringFromSelector(selector) UTF8String];
    const char *type = [NSStringFromClass([receiver class]) UTF8String];
    if (!name || !type || strlen(name) > 180 || strlen(type) > 80)
        return;
    const char *allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_:";
    if (strspn(name, allowed) != strlen(name) || strspn(type, allowed) != strlen(type))
        return;
    int fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0)
        return;
    struct stat metadata;
    if (!fstat(fd, &metadata) && S_ISREG(metadata.st_mode) && metadata.st_uid == geteuid() && !(metadata.st_mode & 077)) {
        char line[264];
        int length = snprintf(line, sizeof(line), "%s %s\n", type, name);
        if (length > 0 && length < sizeof(line)) {
            (void)write(fd, line, length);
        }
    }
    close(fd);
}

static __attribute__((unused)) void WKNativeLogMethod(id receiver, SEL selector) {
    static unsigned records;
    WKNativeLogIdentifier(receiver, selector, &records);
}

static __attribute__((unused)) void WKNativeLogInvocation(id receiver, NSInvocation *invocation) {
    static unsigned records;
    WKNativeLogIdentifier(receiver, invocation.selector, &records);
}

#endif
