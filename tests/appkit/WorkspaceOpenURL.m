#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>
#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <unistd.h>
#include <stdlib.h>
#include <dlfcn.h>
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
    fprintf(stderr, "No real application execution marker: %s\n", [path UTF8String]);
    assert(0);
}

int main(int argc, const char **argv) {
    assert(argc == 3);
    @autoreleasepool {
        setenv("POMLET_URL_TEST_ENV", "inherited-ok", 1);
        NSString *bundlePath = [NSString stringWithUTF8String:argv[1]];
        NSString *secondPath = [NSString stringWithUTF8String:argv[2]];
        NSString *marker = [bundlePath stringByAppendingPathComponent:@"Contents/MacOS/Probe.launched"];
        assert(unlink([marker fileSystemRepresentation]) == 0 || errno == ENOENT);
        assert([[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:bundlePath]]);
        waitForMarker(marker);
        puts("PASS NSWorkspace.openURL actual disposable app execution");

        assert(unlink([marker fileSystemRepresentation]) == 0);
        assert([[NSWorkspace sharedWorkspace] openFile:nil
            withApplication:bundlePath andDeactivate:NO]);
        waitForMarker(marker);
        puts("PASS NSWorkspace nil file path launches the specified application");

        marker = [secondPath stringByAppendingPathComponent:@"Contents/MacOS/Probe.launched"];
        assert(unlink([marker fileSystemRepresentation]) == 0 || errno == ENOENT);
        CFURLRef launched = NULL;
        NSURL *url = [NSURL fileURLWithPath:secondPath];
        assert(LSOpenCFURLRef((CFURLRef)url, &launched) == noErr);
        assert(launched != NULL && CFEqual(launched, (CFURLRef)url));
        CFRelease(launched);
        waitForMarker(marker);
        puts("PASS LSOpenCFURLRef owned launched URL and actual execution");
        typedef OSStatus (*LaunchPath)(const char *, const LSApplicationParameters *);
        LaunchPath launch = (LaunchPath)dlsym(RTLD_DEFAULT, "_LSLaunchExecutableAtPath");
        if (launch != NULL) {
            NSURL *missing = [NSURL fileURLWithPath:[bundlePath stringByAppendingString:@"-missing"]];
            assert(![[NSWorkspace sharedWorkspace] openURL:missing]);
            assert(![[NSWorkspace sharedWorkspace] openURL:nil]);
            assert(![[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"relative"]]);
            assert(![[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://pomlet.invalid/no-network"]]);

            NSString *plain = [bundlePath stringByAppendingString:@".txt"];
            [@"plain file" writeToFile:plain atomically:YES encoding:NSUTF8StringEncoding error:NULL];
            assert(![[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:plain]]);
            NSString *invalid = [bundlePath stringByAppendingString:@".invalid-executable"];
            const unsigned char bytes[] = {0, 1, 2, 3, 4, 5, 6, 7};
            [[NSData dataWithBytes:bytes length:sizeof(bytes)] writeToFile:invalid atomically:YES];
            chmod([invalid fileSystemRepresentation], 0700);
            assert(launch([invalid fileSystemRepresentation], NULL) != noErr);
            assert(launch([plain fileSystemRepresentation], NULL) != noErr);
            assert(launch("/private/var/pomlet-tests/workspace-url/missing-executable", NULL) != noErr);
            puts("PASS invalid URL/non-app/ENOEXEC and unsupported web failures");

            NSString *executable = [secondPath stringByAppendingPathComponent:@"Contents/MacOS/Probe"];
            assert(unlink([marker fileSystemRepresentation]) == 0 || errno == ENOENT);
            LSApplicationParameters parameters = {0};
            NSArray *arguments = @[executable, @"explicit-✓"];
            NSDictionary *environment = @{@"POMLET_URL_TEST_ENV":@"explicit-✓"};
            parameters.argv = (CFArrayRef)arguments;
            parameters.environment = (CFDictionaryRef)environment;
            assert(launch([executable fileSystemRepresentation], &parameters) == noErr);
            waitForMarker(marker);
            puts("PASS inherited and supplied UTF-8 environment/argv execution");
        }
    }
    return 0;
}
