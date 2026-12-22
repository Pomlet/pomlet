#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSString *panel = [NSString localizedStringWithFormat:@"Use %@ with %@ (%ld).", @"Pomlet", @"an owned fixture", (long)7];
        BOOL panelText = [panel isEqualToString:@"Use Pomlet with an owned fixture (7)."];
        NSString *expected = [[[NSString alloc] initWithFormat:@"%.2f / %ld" locale:[NSLocale currentLocale], 1234.5, (long)7] autorelease];
        BOOL currentLocale = [[NSString localizedStringWithFormat:@"%.2f / %ld", 1234.5, (long)7] isEqualToString:expected];
        NSLocale *german = [[[NSLocale alloc] initWithLocaleIdentifier:@"de_DE"] autorelease];
        NSString *localized = [[[NSString alloc] initWithFormat:@"%.2f" locale:german, 12.5] autorelease];
        NSMutableString *mutable = [[[NSMutableString alloc] initWithFormat:@"%.2f" locale:german, 12.5] autorelease];
        BOOL decimal = [localized isEqualToString:@"12,50"] && [mutable isEqualToString:localized];
        BOOL nilRejected = NO;
        NSString *missingFormat = nil;
        @try {
            [NSString localizedStringWithFormat:missingFormat, @"unused"];
        } @catch (NSException *exception) {
            nilRejected = [[exception name] isEqualToString:NSInvalidArgumentException];
        }
        printf("LOCALIZED FORMAT panel=%d currentLocale=%d decimal=%d nilRejected=%d\n", panelText, currentLocale, decimal, nilRejected);
        return panelText && currentLocale && decimal && nilRejected ? 0 : 1;
    }
}
