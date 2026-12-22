// When an archived class is missing, NSKeyedUnarchiver decodes the object with
// the first available class that +classFallbacksForKeyedArchiver named when
// the archive was written, and otherwise asks its delegate
// (-unarchiver:cannotDecodeObjectOfClassName:originalClasses:), as the
// Foundation reference documents for both methods. Covers binary and XML
// archives.
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface Fallback : NSObject <NSCoding>
@property (copy) NSString *value;
@end

@implementation Fallback
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init]) != nil)
        _value = [[coder decodeObjectForKey:@"value"] copy];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.value forKey:@"value"];
}

- (void)dealloc {
    [_value release];
    [super dealloc];
}
@end

@interface Hinted : Fallback
@end

@implementation Hinted
+ (NSArray *)classFallbacksForKeyedArchiver {
    return @[@"FixtureClassThatDoesNotExist", @"Fallback"];
}
@end

@interface Delegate : NSObject <NSKeyedUnarchiverDelegate>
@property (copy) NSString *name;
@property (copy) NSArray *classes;
@end

@implementation Delegate
- (Class)unarchiver:(NSKeyedUnarchiver *)unarchiver cannotDecodeObjectOfClassName:(NSString *)name originalClasses:(NSArray *)classNames {
    self.name = name;
    self.classes = classNames;
    return [Fallback class];
}
@end

static NSData *archive(Class class, NSString *archivedName, NSPropertyListFormat format) {
    Fallback *object = [[[class alloc] init] autorelease];
    object.value = @"kept";
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initRequiringSecureCoding:NO] autorelease];
    archiver.outputFormat = format;
    [archiver setClassName:archivedName forClass:class];
    [archiver encodeObject:@[object, @"second"] forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];
    return archiver.encodedData;
}

static NSArray *unarchive(NSData *data, Delegate *delegate) {
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL] autorelease];
    unarchiver.requiresSecureCoding = NO;
    unarchiver.delegate = delegate;
    NSArray *result = nil;
    @try {
        result = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    } @catch (NSException *exception) {
        printf("exception: %s\n", exception.reason.UTF8String);
    }
    return result;
}

static BOOL decodedAsFallback(NSArray *array) {
    return array.count == 2 && [array[0] isMemberOfClass:[Fallback class]] &&
        [[array[0] value] isEqual:@"kept"] && [array[1] isEqual:@"second"];
}

int main(void) {
    @autoreleasepool {
        NSData *hintedData = archive([Hinted class], @"FixtureRenamedHinted", NSPropertyListBinaryFormat_v1_0);
        NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:hintedData options:0 format:NULL error:NULL];
        BOOL written = NO;
        for (id object in plist[@"$objects"])
            if ([object isKindOfClass:[NSDictionary class]] && [object[@"$classname"] isEqual:@"FixtureRenamedHinted"])
                written = [object[@"$classhints"] isEqual:[Hinted classFallbacksForKeyedArchiver]];

        BOOL binaryHints = decodedAsFallback(unarchive(hintedData, nil));
        BOOL xmlHints = decodedAsFallback(unarchive(archive([Hinted class], @"FixtureRenamedHinted", NSPropertyListXMLFormat_v1_0), nil));

        Delegate *delegate = [[[Delegate alloc] init] autorelease];
        BOOL delegated = decodedAsFallback(unarchive(archive([Fallback class], @"FixtureRenamedPlain", NSPropertyListBinaryFormat_v1_0), delegate)) &&
            [delegate.name isEqual:@"FixtureRenamedPlain"] &&
            [delegate.classes isEqual:(@[@"FixtureRenamedPlain", @"NSObject"])];

        printf("Keyed archive class fallbacks: written=%d binaryHints=%d xmlHints=%d delegated=%d\n",
               written, binaryHints, xmlHints, delegated);
        return written && binaryHints && xmlHints && delegated ? 0 : 2;
    }
}
