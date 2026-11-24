// CFLAGS: -framework Foundation -framework CoreSpotlight -framework UniformTypeIdentifiers
// Copyright (C) 2026 Darling developers
//
// CSSearchableItemAttributeSet and CSSearchableItem storage, copies and shared identifiers, as
// observed on macOS 26. Asserts.
#import <Foundation/Foundation.h>
#import <CoreSpotlight/CoreSpotlight.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>

static unsigned attributeReleases;
@interface AttributeLifetimeProbe : CSSearchableItemAttributeSet @end
@implementation AttributeLifetimeProbe
- (void)dealloc {
    attributeReleases++;
    [super dealloc];
}
@end

int main(void) {
    @autoreleasepool {
        CSSearchableItemAttributeSet *allocated = [CSSearchableItemAttributeSet alloc];
        if (![allocated respondsToSelector:@selector(initWithContentType:)]) {
            fputs("FAIL missing modern attribute initializer\n", stderr);
            [allocated release];
            return 1;
        }
        if (![allocated respondsToSelector:@selector(setIdentifier:)]) {
            fputs("FAIL missing attribute document identifier\n", stderr);
            [allocated release];
            return 1;
        }
        BOOL missingModificationDate = ![allocated respondsToSelector:@selector(setContentModificationDate:)];
        BOOL missingDisplayName = ![allocated respondsToSelector:@selector(setDisplayName:)];
        if (missingModificationDate) {
            fputs("FAIL missing attribute modification date\n", stderr);
        }
        if (missingDisplayName) {
            fputs("FAIL missing attribute display name\n", stderr);
        }
        if (missingModificationDate || missingDisplayName) {
            [allocated release];
            return 1;
        }
        if (![CSSearchableItem instancesRespondToSelector:@selector(setIsUpdate:)]) {
            fputs("FAIL missing searchable item update flag\n", stderr);
            [allocated release];
            return 1;
        }
        UTType *type = [UTType importedTypeWithIdentifier:@"public.text"];
        assert(type != nil && [type.identifier isEqualToString:@"public.text"]);
        CSSearchableItemAttributeSet *attributes = [allocated initWithContentType:type];
        assert([attributes.contentType isEqualToString:type.identifier]);
        assert(attributes.title == nil && attributes.contentCreationDate == nil);
        assert(attributes.creator == nil && attributes.fileSize == nil);
        assert(attributes.thumbnailData == nil && attributes.keywords == nil);
        assert(attributes.contentDescription == nil && attributes.identifier == nil);
        assert(attributes.contentModificationDate == nil && attributes.displayName == nil);
        assert([attributes conformsToProtocol:@protocol(NSCopying)]);

        @autoreleasepool {
            NSMutableString *text = [NSMutableString stringWithString:@"original"];
            NSMutableString *display = [NSMutableString stringWithString:@"display"];
            attributes.displayName = display;
            [display appendString:@"-changed"];
            attributes.identifier = text;
            attributes.title = text;
            attributes.creator = text;
            attributes.contentDescription = text;
            [text appendString:@"-changed"];
            NSMutableString *keyword = [NSMutableString stringWithString:@"first"];
            NSMutableArray *keywords = [NSMutableArray arrayWithObject:keyword];
            attributes.keywords = keywords;
            [keywords addObject:@"second"];
            [keyword appendString:@"-changed"];
            unsigned char bytes[] = {1,2,3};
            NSMutableData *data = [NSMutableData dataWithBytes:bytes length:3];
            attributes.thumbnailData = data;
            ((unsigned char *)data.mutableBytes)[0] = 9;
            NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:123.25];
            NSNumber *size = [NSNumber numberWithDouble:42.5];
            attributes.contentCreationDate = date;
            attributes.contentModificationDate = date;
            attributes.fileSize = size;
            assert(attributes.contentCreationDate == date && attributes.fileSize == size);
            assert(attributes.contentModificationDate == date);
        }
        assert([attributes.displayName isEqualToString:@"display"]);
        assert([attributes.identifier isEqualToString:@"original"]);
        assert([attributes.title isEqualToString:@"original"]);
        assert([attributes.creator isEqualToString:@"original"]);
        assert([attributes.contentDescription isEqualToString:@"original"]);
        assert(attributes.keywords.count == 1);
        assert([attributes.keywords[0] isEqualToString:@"first-changed"]);
        assert(((const unsigned char *)attributes.thumbnailData.bytes)[0] == 1);
        assert(attributes.contentCreationDate.timeIntervalSinceReferenceDate == 123.25);
        assert(attributes.contentModificationDate.timeIntervalSinceReferenceDate == 123.25);
        assert(attributes.fileSize.doubleValue == 42.5);
        CSSearchableItemAttributeSet *snapshot = [attributes copy];
        assert(snapshot.contentModificationDate == attributes.contentModificationDate);
        attributes.identifier = @"document-new";
        assert([snapshot.identifier isEqualToString:@"original"]);
        attributes.displayName = @"display-new";
        assert([snapshot.displayName isEqualToString:@"display"]);
        attributes.title = @"replacement";
        assert([attributes.displayName isEqualToString:@"display-new"]);
        assert(snapshot != attributes && [snapshot.title isEqualToString:@"original"]);
        [(NSMutableString *)attributes.keywords[0] appendString:@"-shared"];
        assert([snapshot.keywords[0] isEqualToString:@"first-changed-shared"]);

        NSMutableString *legacyType = [NSMutableString stringWithString:@"public.text"];
        CSSearchableItemAttributeSet *legacy = [[CSSearchableItemAttributeSet alloc] initWithItemContentType:legacyType];
        CSSearchableItemAttributeSet *legacyCopy = [legacy copy];
        [legacyType appendString:@".changed"];
        assert([legacy.contentType isEqualToString:legacyType]);
        assert(legacyCopy.contentType == legacy.contentType);
        legacy.contentType = legacyType;
        [legacyType appendString:@".setter-change"];
        assert([legacy.contentType isEqualToString:@"public.text.changed"]);

        NSMutableString *unique = [NSMutableString stringWithString:@"a"];
        NSMutableString *domain = [NSMutableString stringWithString:@"domain-a"];
        CSSearchableItem *a = [[CSSearchableItem alloc] initWithUniqueIdentifier:unique domainIdentifier:domain attributeSet:attributes];
        assert(a.isUpdate == NO);
        a.isUpdate = YES;
        [unique appendString:@"-changed"];
        [domain appendString:@"-changed"];
        assert([a.uniqueIdentifier isEqualToString:@"a"]);
        assert([attributes.identifier isEqualToString:@"document-new"]);
        assert([a.domainIdentifier isEqualToString:@"domain-a"]);
        assert(a.attributeSet == attributes && [a conformsToProtocol:@protocol(NSCopying)]);
        CSSearchableItem *b = [[CSSearchableItem alloc] initWithUniqueIdentifier:@"b" domainIdentifier:nil attributeSet:attributes];
        assert([a.uniqueIdentifier isEqualToString:@"b"]);
        assert([b.domainIdentifier isEqualToString:@"domain-a"]);
        assert(a.isUpdate == YES && b.isUpdate == YES);
        b.uniqueIdentifier = @"b-new";
        b.domainIdentifier = @"domain-b";
        assert([a.uniqueIdentifier isEqualToString:@"b-new"]);
        assert([a.domainIdentifier isEqualToString:@"domain-b"]);
        assert([attributes.identifier isEqualToString:@"document-new"]);
        attributes.identifier = @"document-final";
        assert([a.uniqueIdentifier isEqualToString:@"b-new"]);
        CSSearchableItem *itemCopy = [a copy];
        assert(itemCopy != a && itemCopy.attributeSet != a.attributeSet);
        assert(itemCopy.isUpdate == YES);
        b.isUpdate = NO;
        assert(a.isUpdate == NO && b.isUpdate == NO && itemCopy.isUpdate == YES);
        itemCopy.isUpdate = NO;
        a.isUpdate = YES;
        assert(b.isUpdate == YES && itemCopy.isUpdate == NO);
        CSSearchableItemAttributeSet *updateAttributes = [attributes copy];
        CSSearchableItem *fromAttributeCopy = [[CSSearchableItem alloc] initWithUniqueIdentifier:@"attributes-copy"
                                                                             domainIdentifier:nil
                                                                                 attributeSet:updateAttributes];
        assert(fromAttributeCopy.isUpdate == YES);
        fromAttributeCopy.isUpdate = NO;
        assert(a.isUpdate == YES);
        [fromAttributeCopy release];
        [updateAttributes release];
        assert([itemCopy.attributeSet.displayName isEqualToString:@"display-new"]);
        attributes.displayName = @"display-final";
        assert([itemCopy.attributeSet.displayName isEqualToString:@"display-new"]);
        itemCopy.attributeSet.displayName = @"display-copy";
        assert([attributes.displayName isEqualToString:@"display-final"]);
        assert(itemCopy.attributeSet.contentModificationDate == attributes.contentModificationDate);
        attributes.contentModificationDate = [NSDate dateWithTimeIntervalSinceReferenceDate:456.5];
        assert(snapshot.contentModificationDate.timeIntervalSinceReferenceDate == 123.25);
        assert(itemCopy.attributeSet.contentModificationDate.timeIntervalSinceReferenceDate == 123.25);
        assert([itemCopy.attributeSet.identifier isEqualToString:@"document-final"]);
        attributes.identifier = @"document-original-changed";
        assert([itemCopy.attributeSet.identifier isEqualToString:@"document-final"]);
        itemCopy.attributeSet.identifier = @"document-copy";
        assert([attributes.identifier isEqualToString:@"document-original-changed"]);
        itemCopy.uniqueIdentifier = @"copy-id";
        itemCopy.attributeSet.title = @"copy-title";
        assert([a.uniqueIdentifier isEqualToString:@"b-new"]);
        assert([a.attributeSet.title isEqualToString:@"replacement"]);

        CSSearchableItemAttributeSet *fresh = [[CSSearchableItemAttributeSet alloc] initWithContentType:type];
        CSSearchableItem *generated = [[CSSearchableItem alloc] initWithUniqueIdentifier:nil domainIdentifier:nil attributeSet:fresh];
        NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:generated.uniqueIdentifier];
        assert(uuid != nil && generated.domainIdentifier == nil);
        assert(generated.isUpdate == NO);
        [uuid release];
        attributes.identifier = nil;
        assert(attributes.identifier == nil && [a.uniqueIdentifier isEqualToString:@"b-new"]);
        attributes.displayName = nil;
        assert(attributes.displayName == nil && [attributes.title isEqualToString:@"replacement"]);
        attributes.contentType = nil;
        attributes.title = nil;
        attributes.contentCreationDate = nil;
        attributes.contentModificationDate = nil;
        assert(attributes.contentModificationDate == nil);
        attributes.creator = nil;
        attributes.fileSize = nil;
        attributes.thumbnailData = nil;
        attributes.keywords = nil;
        attributes.contentDescription = nil;
        assert(attributes.contentType == nil && attributes.title == nil);
        assert(attributes.contentCreationDate == nil && attributes.creator == nil);
        assert(attributes.fileSize == nil && attributes.thumbnailData == nil);
        assert(attributes.keywords == nil && attributes.contentDescription == nil);
        assert([generated.expirationDate isEqualToDate:[NSDate distantFuture]]);
        NSDate *expiry = [NSDate dateWithTimeIntervalSinceReferenceDate:1000];
        generated.expirationDate = expiry;
        assert([generated.expirationDate isEqualToDate:expiry]);
        CSSearchableItemAttributeSet *replacement = [[CSSearchableItemAttributeSet alloc] initWithContentType:type];
        NSString *generatedID = [[generated.uniqueIdentifier copy] autorelease];
        generated.attributeSet = replacement;
        assert(generated.attributeSet == replacement && [generated.uniqueIdentifier isEqualToString:generatedID]);
        [replacement release];
        [generated release];
        [fresh release];
        [itemCopy release];
        [b release];
        [a release];
        [legacyCopy release];
        [legacy release];
        [snapshot release];
        [attributes release];
    }
    @autoreleasepool {
        UTType *type = [UTType importedTypeWithIdentifier:@"public.text"];
        AttributeLifetimeProbe *attributes = [[AttributeLifetimeProbe alloc] initWithContentType:type];
        CSSearchableItem *item = [[CSSearchableItem alloc] initWithUniqueIdentifier:@"owned" domainIdentifier:nil attributeSet:attributes];
        [attributes release];
        assert(attributeReleases == 0);
        assert([item.attributeSet isKindOfClass:[AttributeLifetimeProbe class]]);
        [item release];
    }
    assert(attributeReleases == 1);
    puts("SEARCHABLE ATTRIBUTES/ITEMS PASS");
    return 0;
}
