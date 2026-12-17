// UNNotificationCategory factories with a hidden-previews placeholder and a summary format, and their secure coding.
#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *label)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        UNNotificationCategory *plain = [UNNotificationCategory categoryWithIdentifier:@"plain" actions:@[] intentIdentifiers:@[] options:0];
        expect([plain.hiddenPreviewsBodyPlaceholder isEqualToString:@""] && [plain.categorySummaryFormat isEqualToString:@""],
                "a category without them has empty placeholder and summary format");

        UNNotificationCategory *placeholder = [UNNotificationCategory categoryWithIdentifier:@"p" actions:@[] intentIdentifiers:@[]
                                                                hiddenPreviewsBodyPlaceholder:@"%u messages" options:UNNotificationCategoryOptionCustomDismissAction];
        expect([placeholder.hiddenPreviewsBodyPlaceholder isEqualToString:@"%u messages"] && placeholder.options == UNNotificationCategoryOptionCustomDismissAction,
                "the placeholder factory keeps the placeholder and options");

        UNNotificationCategory *full = [UNNotificationCategory categoryWithIdentifier:@"f" actions:@[] intentIdentifiers:@[@"i"]
                                                         hiddenPreviewsBodyPlaceholder:@"hidden" categorySummaryFormat:@"%u more from %@"
                                                                               options:UNNotificationCategoryOptionHiddenPreviewsShowTitle];
        expect([full.identifier isEqualToString:@"f"] && [full.intentIdentifiers isEqualToArray:@[@"i"]] &&
                [full.hiddenPreviewsBodyPlaceholder isEqualToString:@"hidden"] && [full.categorySummaryFormat isEqualToString:@"%u more from %@"],
                "the summary format factory keeps every argument");

        NSError *error = nil;
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:full requiringSecureCoding:YES error:&error];
        UNNotificationCategory *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[UNNotificationCategory class] fromData:data error:&error];
        expect([decoded.hiddenPreviewsBodyPlaceholder isEqualToString:@"hidden"] && [decoded.categorySummaryFormat isEqualToString:@"%u more from %@"],
                "placeholder and summary format survive secure coding");
    }
    return failures != 0;
}
