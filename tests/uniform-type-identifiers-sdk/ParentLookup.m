#import <OrielUTTypeBackend/OrielUTTypeBackend.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CoreServices/CoreServices.h>
#include <assert.h>
#include <objc/runtime.h>

static NSUInteger fallbackBundleReads;

@interface NSBundle (OrielFallbackProbe)
+ (NSBundle *)oriel_countedBundleWithPath:(NSString *)path;
@end

@implementation NSBundle (OrielFallbackProbe)
+ (NSBundle *)oriel_countedBundleWithPath:(NSString *)path
{
    if ([path isEqualToString:@"/System/Library/Frameworks/CoreServices.framework"])
        ++fallbackBundleReads;
    return [self oriel_countedBundleWithPath:path];
}
@end

static BOOL conforms(NSString *identifier, NSString *parent)
{
    return OrielUTTypeConforms([UTType importedTypeWithIdentifier:identifier],
                              [UTType importedTypeWithIdentifier:parent]);
}

int main(void)
{
    @autoreleasepool {
        Method original = class_getClassMethod([NSBundle class], @selector(bundleWithPath:));
        Method counted = class_getClassMethod([NSBundle class], @selector(oriel_countedBundleWithPath:));
        assert(original && counted);
        method_exchangeImplementations(original, counted);

        assert(conforms(@"PUBLIC.PNG", @"public.data"));
        assert(!conforms(@"public.png", @"public.text"));
        assert(!conforms(@"org.oriel.unknown", @"public.data"));
        assert(conforms(@"public.heic", @"public.image"));
        UTType *data = [UTType importedTypeWithIdentifier:@"public.data"];
        UTType *custom = [UTType importedTypeWithIdentifier:@"org.oriel.explicit" conformingToType:data];
        assert(OrielUTTypeConforms(custom, data));
        assert(OrielUTTypeConforms(custom, custom));
        for (unsigned i = 0; i < 100; ++i)
            assert(!conforms(@"org.oriel.unknown", @"public.data"));
        fprintf(stderr, "Fallback bundle reads: %lu\n", (unsigned long)fallbackBundleReads);
        assert(fallbackBundleReads <= 1);
        method_exchangeImplementations(original, counted);
        puts("UTTYPE PARENT LOOKUP PASS transitive+fallback+explicit-parent+identity+fallback-reuse");
    }
}
