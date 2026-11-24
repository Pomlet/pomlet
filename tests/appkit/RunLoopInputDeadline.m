#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static void deadlineExpired(int number) {
    const char message[] = "RUNLOOP INPUT DEADLINE FAIL: native alarm expired\n";
    write(STDOUT_FILENO, message, sizeof(message) - 1);
    _exit(2);
}

static void input(void *unused) {}

int main(void) {
    @autoreleasepool {
        signal(SIGALRM, deadlineExpired);
        alarm(2);

        CFRunLoopSourceContext context = {0};
        context.perform = input;
        CFRunLoopSourceRef source = CFRunLoopSourceCreate(NULL, 0, &context);
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
        NSRunLoop *loop = [NSRunLoop currentRunLoop];
        CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
        [loop acceptInputForMode:NSDefaultRunLoopMode
                     beforeDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
        double future = CFAbsoluteTimeGetCurrent() - start;
        start = CFAbsoluteTimeGetCurrent();
        [loop acceptInputForMode:NSDefaultRunLoopMode
                     beforeDate:[NSDate dateWithTimeIntervalSinceNow:-1]];
        double past = CFAbsoluteTimeGetCurrent() - start;
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
        CFRelease(source);

        alarm(0);
        BOOL valid = future >= .025 && future < .8 && past < .1;
        printf("RUNLOOP INPUT DEADLINE: future=%.3f past=%.3f pass=%d\n", future, past, valid);
        return valid ? 0 : 1;
    }
}
