#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static NSString *const translationKey = @"NSDoNotTranslateAutoresizingMask";

@interface ArchiveTypedView : NSView
@end
@implementation ArchiveTypedView
@end

@interface ArchiveDefaultFalseView : NSView
@end
@implementation ArchiveDefaultFalseView
- (id)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    self.translatesAutoresizingMaskIntoConstraints = NO;
    return self;
}
@end

@interface TranslationArchiveProxy : NSObject <NSCoding>
@property NSInteger mode;
@property BOOL custom;
@property BOOL defaultFalse;
@end
@implementation TranslationArchiveProxy
- (Class)classForKeyedArchiver {
    return NSClassFromString(self.custom ? @"NSCustomView" : @"NSView");
}
- (void)encodeWithCoder:(NSCoder *)coder {
    if (self.custom)
        [coder encodeObject:self.defaultFalse ? @"ArchiveDefaultFalseView" : @"ArchiveTypedView"
                     forKey:@"NSClassName"];
    [coder encodeRect:NSMakeRect(0, 0, 64, 20) forKey:@"NSFrame"];
    [coder encodeInt:256 forKey:@"NSvFlags"];
    if (self.mode >= 0)
        [coder encodeBool:self.mode != 0 forKey:translationKey];
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

static NSData *archive(id object) {
    NSMutableData *bytes = [NSMutableData data];
    NSKeyedArchiver *coder = [[NSKeyedArchiver alloc] initForWritingWithMutableData:bytes];
    [coder encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
    [coder finishEncoding];
    return bytes;
}

static void checkKeys(NSData *bytes, NSUInteger expectedCount, BOOL expectedValue) {
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:bytes
        options:NSPropertyListImmutable format:NULL error:NULL];
    assert(plist != nil);
    NSUInteger count = 0;
    for (id object in [plist objectForKey:@"$objects"]) {
        if (![object isKindOfClass:[NSDictionary class]]) continue;
        NSNumber *value = [object objectForKey:translationKey];
        if (value) {
            assert(value.boolValue == expectedValue);
            count++;
        }
    }
    assert(count == expectedCount);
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
            for (NSInteger child = 0; child <= 1; child++) {
                for (NSInteger mode = -1; mode <= 1; mode++) {
                    NSString *name = [NSString stringWithFormat:@"typed-%ld-%ld-%ld.archive",
                        (long)subclass, (long)child, (long)mode];
                    NSString *path = [folder stringByAppendingPathComponent:name];
                    NSData *bytes;
                    if (read) {
                        bytes = [NSData dataWithContentsOfFile:path];
                    } else {
                        Class type = subclass ? [ArchiveTypedView class] : [NSView class];
                        NSView *root = [[type alloc] initWithFrame:NSMakeRect(0, 0, 64, 20)];
                        if (mode >= 0) root.translatesAutoresizingMaskIntoConstraints = mode != 0;
                        if (child) {
                            NSView *view = [[NSView alloc] initWithFrame:NSZeroRect];
                            view.translatesAutoresizingMaskIntoConstraints = NO;
                            [root addSubview:view];
                            [root addConstraint:[NSLayoutConstraint constraintWithItem:view
                                attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual
                                toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:12]];
                        }
                        bytes = archive(root);
                    }
                    assert(bytes != nil);
                    checkKeys(bytes, (mode == 0) + child, YES);
                    if (write) assert([bytes writeToFile:path atomically:YES]);

                    NSView *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:bytes];
                    assert(decoded != nil && decoded.translatesAutoresizingMaskIntoConstraints == (mode != 0));
                    assert(decoded.subviews.count == (NSUInteger)child);
                    if (child) assert(![[decoded.subviews objectAtIndex:0] translatesAutoresizingMaskIntoConstraints]);
                    printf("AUTORESIZING ARCHIVE typed subclass=%ld child=%ld mode=%ld PASS\n",
                        (long)subclass, (long)child, (long)mode);
                }
            }
        }

        for (NSInteger custom = 0; custom <= 1; custom++) {
            for (NSInteger defaultFalse = 0; defaultFalse <= custom; defaultFalse++) {
                for (NSInteger mode = -1; mode <= 1; mode++) {
                    NSString *name = [NSString stringWithFormat:@"legacy-%ld-%ld-%ld.archive",
                        (long)custom, (long)defaultFalse, (long)mode];
                    NSString *path = [folder stringByAppendingPathComponent:name];
                    NSData *bytes;
                    if (read) {
                        bytes = [NSData dataWithContentsOfFile:path];
                    } else {
                        TranslationArchiveProxy *proxy = [TranslationArchiveProxy new];
                        proxy.mode = mode;
                        proxy.custom = custom;
                        proxy.defaultFalse = defaultFalse;
                        bytes = archive(proxy);
                    }
                    assert(bytes != nil);
                    checkKeys(bytes, mode >= 0, mode == 1);
                    if (write) assert([bytes writeToFile:path atomically:YES]);

                    NSView *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:bytes];
                    assert([decoded isKindOfClass:[NSView class]]);
                    // Native keeps an NSCustomView placeholder until nib instantiation;
                    // Darling materializes its named class during keyed decoding.
                    BOOL materialized = [decoded isKindOfClass:[ArchiveDefaultFalseView class]];
                    BOOL expected = mode < 0 ? !(defaultFalse && materialized) : mode == 0;
                    assert(decoded.translatesAutoresizingMaskIntoConstraints == expected);
                    printf("AUTORESIZING ARCHIVE legacy custom=%ld defaultFalse=%ld mode=%ld materialized=%d PASS\n",
                        (long)custom, (long)defaultFalse, (long)mode, materialized);
                }
            }
        }
    }
    puts("AUTORESIZING ARCHIVE PASS");
    return 0;
}
