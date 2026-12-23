// Old-style property lists end every dictionary entry with ';' and allow a trailing ',' in arrays.
// Expected results were observed on macOS 27.2.1 (26B131, arm64) through NSPropertyListSerialization.
#import <Foundation/Foundation.h>
#include <stdio.h>

typedef struct {
    const char *name;
    const char *input;
    BOOL valid;
} Case;

static const Case cases[] = {
    {"terminated entry", "{ a = b; }", YES},
    {"terminated array entry", "{ a = (x); }", YES},
    {"empty dictionary", "{ }", YES},
    {"array trailing comma", "( a, b, )", YES},
    {"entry without semicolon", "{ a = b }", NO},
    {"last entry without semicolon", "{ a = b; c = d }", NO},
    {"nested entry without semicolon", "{ a = { x = y; } }", NO},
    {"array entry without semicolon", "{\ntypes = ( sup )\n\n}", NO},
    {"key without value", "{ a; }", YES},
};

int main(void)
{
    @autoreleasepool {
        int failures = 0;

        for (size_t idx = 0; idx < sizeof(cases) / sizeof(cases[0]); idx++) {
            const Case *c = &cases[idx];
            NSData *data = [NSData dataWithBytes:c->input length:strlen(c->input)];
            NSError *error = nil;
            id plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:&error];
            BOOL pass = c->valid ? plist != nil : plist == nil && error != nil;

            printf("%s: %s => %s\n", pass ? "PASS" : "FAIL", c->name, plist ? "read" : "error");
            if (!pass)
                failures++;
        }

        return failures ? 1 : 0;
    }
}
