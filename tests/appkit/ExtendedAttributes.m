#import <Foundation/Foundation.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/xattr.h>
#include <sys/attr.h>
#include <unistd.h>

static BOOL containsName(const char *names, ssize_t size, const char *name) {
    for (ssize_t i = 0; i < size; i += strlen(names + i) + 1)
        if (strcmp(names + i, name) == 0) return YES;
    return NO;
}

int main(void) {
    @autoreleasepool {
        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        NSFileManager *manager = [NSFileManager defaultManager];
        if (![manager createDirectoryAtPath:directory withIntermediateDirectories:NO attributes:nil error:NULL]) return 2;
        NSString *path = [directory stringByAppendingPathComponent:@"attribute-fixture"];
        int fd = open(path.fileSystemRepresentation, O_CREAT | O_EXCL | O_RDWR, 0600);
        if (fd < 0) {
            [manager removeItemAtPath:directory error:NULL];
            return 2;
        }
        const char *name = "com.apple.FinderInfo";
        const char payload[32] = "pomlet fixture";
        const char replacement[32] = "new";
        char buffer[128] = {0};

        errno = 0;
        BOOL absent = getxattr(directory.fileSystemRepresentation, name, NULL, 0, 0, 0) == -1 && errno == ENOATTR;
        BOOL write = setxattr(path.fileSystemRepresentation, name, payload, sizeof(payload), 0, XATTR_CREATE) == 0;
        BOOL size = getxattr(path.fileSystemRepresentation, name, NULL, 0, 0, 0) == sizeof(payload);
        BOOL read = getxattr(path.fileSystemRepresentation, name, buffer, sizeof(buffer), 0, 0) == sizeof(payload) &&
            memcmp(buffer, payload, sizeof(payload)) == 0;
        struct attrlist attributes = {0};
        attributes.bitmapcount = ATTR_BIT_MAP_COUNT;
        attributes.commonattr = ATTR_CMN_FNDRINFO;
        struct { uint32_t length; char finder[32]; } metadata;
        BOOL finder = getattrlist(path.fileSystemRepresentation, &attributes, &metadata, sizeof(metadata), 0) == 0 &&
            metadata.length == sizeof(metadata) && memcmp(metadata.finder, payload, sizeof(payload)) == 0;
        finder &= fgetattrlist(fd, &attributes, &metadata, sizeof(metadata), 0) == 0 &&
            memcmp(metadata.finder, payload, sizeof(payload)) == 0;
        errno = 0;
        BOOL create = fsetxattr(fd, name, payload, sizeof(payload), 0, XATTR_CREATE) == -1 && errno == EEXIST;
        BOOL replace = fsetxattr(fd, name, replacement, sizeof(replacement), 0, XATTR_REPLACE) == 0 &&
            fgetxattr(fd, name, buffer, sizeof(buffer), 0, 0) == sizeof(replacement) && memcmp(buffer, replacement, sizeof(replacement)) == 0;
        const char *second = "user.pomlet";
        BOOL secondName = fsetxattr(fd, second, payload, sizeof(payload), 0, XATTR_CREATE) == 0;
        ssize_t required = listxattr(path.fileSystemRepresentation, NULL, 0, 0);
        ssize_t listed = flistxattr(fd, buffer, sizeof(buffer), 0);
        BOOL list = secondName && required == strlen(name) + strlen(second) + 2 && listed == required &&
            containsName(buffer, listed, name) && containsName(buffer, listed, second);
        errno = 0;
        BOOL bounded = listxattr(path.fileSystemRepresentation, buffer, 1, 0) == -1 && errno == ERANGE;
        BOOL remove = fremovexattr(fd, name, 0) == 0;
        errno = 0;
        remove &= getxattr(path.fileSystemRepresentation, name, NULL, 0, 0, 0) == -1 && errno == ENOATTR;
        BOOL pathRemove = setxattr(path.fileSystemRepresentation, name, payload, sizeof(payload), 0, 0) == 0 &&
            removexattr(path.fileSystemRepresentation, name, 0) == 0;
        printf("Extended attributes: absent=%d write=%d size=%d read=%d finder=%d create=%d replace=%d list=%d bounded=%d remove=%d pathRemove=%d\n",
               absent, write, size, read, finder, create, replace, list, bounded, remove, pathRemove);
        close(fd);
        [manager removeItemAtPath:directory error:NULL];
        return absent && write && size && read && finder && create && replace && list && bounded && remove && pathRemove ? 0 : 2;
    }
}
