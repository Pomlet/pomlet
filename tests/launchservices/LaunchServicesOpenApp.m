#import <Foundation/Foundation.h>
#import <CoreServices/CoreServices.h>
#include <assert.h>
#include <errno.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/stat.h>

static void waitForMarker(NSString *path) {
    for (int attempt = 0; attempt < 100; attempt++) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
            NSString *contents = [NSString stringWithContentsOfFile:path
                encoding:NSUTF8StringEncoding error:NULL];
            assert([contents isEqualToString:@"actual disposable application execution\n"]);
            return;
        }
        usleep(50000);
    }
    assert(!"Disposable application did not execute");
}

int main(int argc, const char **argv) {
    assert(argc == 2);
    @autoreleasepool {
        setenv("POMLET_URL_TEST_ENV", "inherited-ok", 1);
        NSString *bundlePath = [NSString stringWithUTF8String:argv[1]];
        NSString *marker = [bundlePath stringByAppendingPathComponent:@"Contents/MacOS/Probe.launched"];
        assert(unlink([marker fileSystemRepresentation]) == 0 || errno == ENOENT);
        NSURL *url = [NSURL fileURLWithPath:bundlePath];
        CFURLRef launched = NULL;
        assert(LSOpenCFURLRef((CFURLRef)url, &launched) == noErr);
        assert(launched != NULL && CFEqual(launched, (CFURLRef)url));
        CFRelease(launched);
        waitForMarker(marker);

        typedef OSStatus (*LaunchPath)(const char *, const LSApplicationParameters *);
        LaunchPath launch = (LaunchPath)dlsym(RTLD_DEFAULT, "_LSLaunchExecutableAtPath");
        assert(launch != NULL);
        NSString *invalid = [bundlePath stringByAppendingString:@".invalid-executable"];
        const unsigned char bytes[] = {0, 1, 2, 3, 4, 5, 6, 7};
        [[NSData dataWithBytes:bytes length:sizeof(bytes)] writeToFile:invalid atomically:YES];
        chmod([invalid fileSystemRepresentation], 0700);
        assert(launch([invalid fileSystemRepresentation], NULL) != noErr);
        assert(launch("/private/var/pomlet-tests/workspace-url/missing-executable", NULL) != noErr);

        NSString *executable = [bundlePath stringByAppendingPathComponent:@"Contents/MacOS/Probe"];
        assert(unlink([marker fileSystemRepresentation]) == 0 || errno == ENOENT);
        LSApplicationParameters parameters = {0};
        NSArray *arguments = @[executable, @"explicit-✓"];
        NSDictionary *environment = @{@"POMLET_URL_TEST_ENV":@"explicit-✓"};
        parameters.argv = (CFArrayRef)arguments;
        parameters.environment = (CFDictionaryRef)environment;
        assert(launch([executable fileSystemRepresentation], &parameters) == noErr);
        waitForMarker(marker);
        assert(unlink([marker fileSystemRepresentation]) == 0 || errno == ENOENT);
        const unichar nulCharacters[] = {'a', 0, 'b'};
        NSString *embeddedNUL = [NSString stringWithCharacters:nulCharacters length:3];
        assert([embeddedNUL length] == 3);
        parameters.argv = (CFArrayRef)@[executable, embeddedNUL];
        assert(launch([executable fileSystemRepresentation], &parameters) == paramErr);

        parameters.argv = (CFArrayRef)arguments;
        NSArray *invalidEnvironments = @[
            @{embeddedNUL:@"explicit-✓"},
            @{@"POMLET_URL_TEST_ENV":embeddedNUL},
            @{@"":@"explicit-✓"},
            @{@"POMLET=URL_TEST_ENV":@"explicit-✓"}
        ];
        for (NSDictionary *invalidEnvironment in invalidEnvironments) {
            parameters.environment = (CFDictionaryRef)invalidEnvironment;
            assert(launch([executable fileSystemRepresentation], &parameters) == paramErr);
        }
        assert(![[NSFileManager defaultManager] fileExistsAtPath:marker]);
        puts("PASS LaunchServices rejects embedded NUL arguments/keys/values and malformed environment keys");
        puts("PASS LaunchServices local application execution, owned URL, exec errors and environments");
    }
    return 0;
}
