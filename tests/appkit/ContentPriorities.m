#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

@interface PriorityView : NSView
@end
@implementation PriorityView
@end

struct Priorities {
    float horizontalHugging, verticalHugging;
    float horizontalCompression, verticalCompression;
};
static const struct Priorities defaults = {250, 250, 750, 750};

@interface PriorityArchive : NSObject <NSCoding>
@property BOOL custom;
@property NSInteger mode;
@end
@implementation PriorityArchive
- (Class)classForKeyedArchiver {
    return self.custom ? NSClassFromString(@"NSCustomView") : [NSView class];
}
- (void)encodeWithCoder:(NSCoder *)coder {
    if (self.custom)
        [coder encodeObject:@"PriorityView" forKey:@"NSClassName"];
    [coder encodeSize:NSMakeSize(64, 32) forKey:@"NSFrameSize"];
    [coder encodeInt:256 forKey:@"NSvFlags"];
    if (self.mode >= 0) {
        NSSize hugging = self.mode == 0 ? NSZeroSize : NSMakeSize(123.5, 234.5);
        NSSize compression = self.mode == 0 ? NSZeroSize : NSMakeSize(999.5, 876.5);
        [coder encodeSize:hugging forKey:@"NSHuggingPriority"];
        [coder encodeSize:compression forKey:@"NSAntiCompressionPriority"];
    }
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

static void verifyPriorities(NSView *view, struct Priorities expected) {
    assert(view != nil);
    assert([view contentHuggingPriorityForOrientation:NSLayoutConstraintOrientationHorizontal] == expected.horizontalHugging);
    assert([view contentHuggingPriorityForOrientation:NSLayoutConstraintOrientationVertical] == expected.verticalHugging);
    assert([view contentCompressionResistancePriorityForOrientation:NSLayoutConstraintOrientationHorizontal] == expected.horizontalCompression);
    assert([view contentCompressionResistancePriorityForOrientation:NSLayoutConstraintOrientationVertical] == expected.verticalCompression);
}

static void checkEncoding(NSData *bytes, struct Priorities expected) {
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:bytes
        options:NSPropertyListImmutable format:NULL error:NULL];
    assert(plist != nil);
    NSUInteger hugging = 0, compression = 0;
    for (id object in [plist objectForKey:@"$objects"]) {
        if (![object isKindOfClass:[NSDictionary class]]) continue;
        hugging += [object objectForKey:@"NSHuggingPriority"] != nil;
        compression += [object objectForKey:@"NSAntiCompressionPriority"] != nil;
    }
    assert(hugging == (expected.horizontalHugging != 250 || expected.verticalHugging != 250));
    assert(compression == (expected.horizontalCompression != 750 || expected.verticalCompression != 750));
}

static void roundtrip(NSString *name, id original, struct Priorities expected,
                      NSString *folder, BOOL write, BOOL read, BOOL checkOriginalEncoding) {
    NSString *path = [folder stringByAppendingPathComponent:[name stringByAppendingString:@".archive"]];
    NSData *bytes = read ? [NSData dataWithContentsOfFile:path] :
        [NSKeyedArchiver archivedDataWithRootObject:original];
    assert(bytes != nil);
    if (write) assert([bytes writeToFile:path atomically:YES]);
    if (checkOriginalEncoding) checkEncoding(bytes, expected);

    NSView *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:bytes];
    verifyPriorities(decoded, expected);
    // A present zero pair is decoded directly on native, although its public
    // setter rejects zero. Re-encoding must preserve the decoded zero values.
    NSData *again = [NSKeyedArchiver archivedDataWithRootObject:decoded];
    checkEncoding(again, expected);
    verifyPriorities([NSKeyedUnarchiver unarchiveObjectWithData:again], expected);
    printf("CONTENT PRIORITIES %s PASS\n", name.UTF8String);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        assert(argc == 1 || (argc == 3 &&
            (!strcmp(argv[1], "--write") || !strcmp(argv[1], "--read"))));
        BOOL write = argc == 3 && !strcmp(argv[1], "--write");
        BOOL read = argc == 3 && !strcmp(argv[1], "--read");
        NSString *folder = argc == 3 ? [NSString stringWithUTF8String:argv[2]] : nil;
        if (write)
            assert([[NSFileManager defaultManager] createDirectoryAtPath:folder
                withIntermediateDirectories:YES attributes:nil error:NULL]);

        for (NSInteger subclass = 0; subclass <= 1; subclass++) {
            Class type = subclass ? [PriorityView class] : [NSView class];
            for (NSInteger initializer = 0; initializer < 3; initializer++) {
                NSView *view = initializer == 0 ? [type new] : initializer == 1 ? [[type alloc] init] :
                    [[type alloc] initWithFrame:NSMakeRect(0, 0, 64, 32)];
                verifyPriorities(view, defaults);
                NSString *name = [NSString stringWithFormat:@"defaults-%ld-%ld", (long)subclass, (long)initializer];
                roundtrip(name, view, defaults, folder, write, read, YES);
            }

            const struct Priorities custom[] = {
                {123.5, 250, 750, 750},
                {250, 250, 999.5, 876.5},
                {123.5, 234.5, 999.5, 876.5},
            };
            for (NSUInteger index = 0; index < sizeof custom / sizeof *custom; index++) {
                struct Priorities value = custom[index];
                NSView *view = [[type alloc] initWithFrame:NSZeroRect];
                [view setContentHuggingPriority:value.horizontalHugging forOrientation:NSLayoutConstraintOrientationHorizontal];
                [view setContentHuggingPriority:value.verticalHugging forOrientation:NSLayoutConstraintOrientationVertical];
                [view setContentCompressionResistancePriority:value.horizontalCompression forOrientation:NSLayoutConstraintOrientationHorizontal];
                [view setContentCompressionResistancePriority:value.verticalCompression forOrientation:NSLayoutConstraintOrientationVertical];
                verifyPriorities(view, value);
                NSString *name = [NSString stringWithFormat:@"custom-%ld-%lu", (long)subclass, (unsigned long)index];
                roundtrip(name, view, value, folder, write, read, YES);
            }
        }

        for (NSInteger custom = 0; custom <= 1; custom++) {
            for (NSInteger mode = -1; mode <= 1; mode++) {
                PriorityArchive *proxy = [PriorityArchive new];
                proxy.custom = custom;
                proxy.mode = mode;
                struct Priorities expected = mode < 0 ? defaults : mode == 0 ?
                    (struct Priorities){0, 0, 0, 0} : (struct Priorities){123.5, 234.5, 999.5, 876.5};
                NSString *name = [NSString stringWithFormat:@"legacy-%ld-%ld", (long)custom, (long)mode];
                roundtrip(name, proxy, expected, folder, write, read, NO);
            }
        }
    }
    puts("CONTENT PRIORITIES PASS");
    return 0;
}
