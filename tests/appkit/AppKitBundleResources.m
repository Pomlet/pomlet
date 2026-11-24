#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleForClass:[NSView class]];
        NSString *bindings = [bundle pathForResource:@"StandardKeyBindings" ofType:@"keyBindings"];
        assert(bindings != nil);
        NSDictionary *commands = [NSDictionary dictionaryWithContentsOfFile:bindings];
        assert([[commands objectForKey:@"0x000D"] isEqualToString:@"insertNewline:"]);

        NSString *resources = [bindings stringByDeletingLastPathComponent];
        NSFileManager *manager = [NSFileManager defaultManager];
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtPath:resources];
        NSUInteger files = 0;
        for (NSString *relative in enumerator) {
            NSString *path = [resources stringByAppendingPathComponent:relative];
            BOOL directory = NO;
            assert([manager fileExistsAtPath:path isDirectory:&directory]);
            if (directory)
                continue;

            NSError *error = nil;
            NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&error];
            if (data == nil)
                fprintf(stderr, "Unreadable AppKit resource %s error=%ld\n",
                        [relative UTF8String], (long)error.code);
            assert(data != nil);
            ++files;
        }
        assert(files > 0);
        printf("APPKIT RESOURCES PASS readable=%lu\n", (unsigned long)files);
    }
}
