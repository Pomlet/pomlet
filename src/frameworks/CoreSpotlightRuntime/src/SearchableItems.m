#import <CoreSpotlight/CoreSpotlight.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>

@interface OrielCSSearchableAttributesState : NSObject <NSCopying> {
    NSString *_contentType;
    NSString *_identifier;
    NSString *_title;
    NSString *_displayName;
    NSString *_creator;
    NSString *_contentDescription;
    NSArray *_keywords;
    NSData *_thumbnailData;
    NSDate *_contentCreationDate;
    NSDate *_contentModificationDate;
    NSNumber *_fileSize;
    NSString *_uniqueIdentifier;
    NSString *_domainIdentifier;
    BOOL _isUpdate;
}
@property(copy) NSString *contentType;
@property(copy) NSString *identifier;
@property(copy) NSString *title;
@property(copy) NSString *displayName;
@property(copy) NSString *creator;
@property(copy) NSString *contentDescription;
@property(copy) NSArray *keywords;
@property(copy) NSData *thumbnailData;
@property(retain) NSDate *contentCreationDate;
@property(retain) NSDate *contentModificationDate;
@property(retain) NSNumber *fileSize;
@property(copy) NSString *uniqueIdentifier;
@property(copy) NSString *domainIdentifier;
@property(assign) BOOL isUpdate;
- (instancetype)initWithLegacyContentType:(NSString *)type;
@end

@implementation OrielCSSearchableAttributesState
@synthesize contentType = _contentType, identifier = _identifier;
@synthesize title = _title, displayName = _displayName, creator = _creator;
@synthesize contentDescription = _contentDescription, keywords = _keywords;
@synthesize thumbnailData = _thumbnailData, contentCreationDate = _contentCreationDate;
@synthesize contentModificationDate = _contentModificationDate;
@synthesize fileSize = _fileSize, uniqueIdentifier = _uniqueIdentifier, domainIdentifier = _domainIdentifier;
@synthesize isUpdate = _isUpdate;

- (instancetype)initWithLegacyContentType:(NSString *)type {
    if ((self = [super init])) {
        // Native's legacy constructor retains its input; the setter copies.
        _contentType = [type retain];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    OrielCSSearchableAttributesState *copy = [[[self class] allocWithZone:zone] init];
    // The metadata snapshot shares stored values, including a mutable type
    // retained by the legacy initializer. Subsequent setters remain independent.
    copy->_contentType = [_contentType retain];
    copy->_identifier = [_identifier retain];
    copy->_title = [_title retain];
    copy->_displayName = [_displayName retain];
    copy->_creator = [_creator retain];
    copy->_contentDescription = [_contentDescription retain];
    copy->_keywords = [_keywords retain];
    copy->_thumbnailData = [_thumbnailData retain];
    copy->_contentCreationDate = [_contentCreationDate retain];
    copy->_contentModificationDate = [_contentModificationDate retain];
    copy->_fileSize = [_fileSize retain];
    copy->_uniqueIdentifier = [_uniqueIdentifier retain];
    copy->_domainIdentifier = [_domainIdentifier retain];
    copy->_isUpdate = _isUpdate;
    return copy;
}

- (void)dealloc {
    [_contentType release];
    [_identifier release];
    [_title release];
    [_displayName release];
    [_creator release];
    [_contentDescription release];
    [_keywords release];
    [_thumbnailData release];
    [_contentCreationDate release];
    [_contentModificationDate release];
    [_fileSize release];
    [_uniqueIdentifier release];
    [_domainIdentifier release];
    [super dealloc];
}
@end

static unsigned char OrielAttributesStateKey;

static OrielCSSearchableAttributesState *OrielAttributesState(CSSearchableItemAttributeSet *attributes) {
    return objc_getAssociatedObject(attributes, &OrielAttributesStateKey);
}

static OrielCSSearchableAttributesState *OrielEnsureAttributesState(CSSearchableItemAttributeSet *attributes) {
    @synchronized (attributes) {
        OrielCSSearchableAttributesState *state = OrielAttributesState(attributes);
        if (state == nil) {
            state = [[[OrielCSSearchableAttributesState alloc] init] autorelease];
            objc_setAssociatedObject(attributes, &OrielAttributesStateKey, state, OBJC_ASSOCIATION_RETAIN);
        }
        return state;
    }
}

@interface CSSearchableItemAttributeSet (OrielAttributeStorage) <NSCopying>
@end

@implementation CSSearchableItemAttributeSet (OrielAttributeStorage)
- (instancetype)initWithContentType:(UTType *)type {
    return [self initWithItemContentType:[type identifier]];
}

- (instancetype)initWithItemContentType:(NSString *)type {
    if ((self = [super init])) {
        OrielCSSearchableAttributesState *state = [[OrielCSSearchableAttributesState alloc] initWithLegacyContentType:type];
        objc_setAssociatedObject(self, &OrielAttributesStateKey, state, OBJC_ASSOCIATION_RETAIN);
        [state release];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    CSSearchableItemAttributeSet *copy = [[[self class] allocWithZone:zone] init];
    OrielCSSearchableAttributesState *state = [OrielEnsureAttributesState(self) copyWithZone:zone];
    objc_setAssociatedObject(copy, &OrielAttributesStateKey, state, OBJC_ASSOCIATION_RETAIN);
    [state release];
    return copy;
}

- (NSString *)contentType { return OrielAttributesState(self).contentType; }
- (void)setContentType:(NSString *)value { OrielEnsureAttributesState(self).contentType = value; }

- (NSString *)identifier { return OrielAttributesState(self).identifier; }
- (void)setIdentifier:(NSString *)value { OrielEnsureAttributesState(self).identifier = value; }

- (NSString *)title { return OrielAttributesState(self).title; }
- (void)setTitle:(NSString *)value { OrielEnsureAttributesState(self).title = value; }

- (NSString *)displayName { return OrielAttributesState(self).displayName; }
- (void)setDisplayName:(NSString *)value { OrielEnsureAttributesState(self).displayName = value; }

- (NSString *)creator { return OrielAttributesState(self).creator; }
- (void)setCreator:(NSString *)value { OrielEnsureAttributesState(self).creator = value; }

- (NSString *)contentDescription { return OrielAttributesState(self).contentDescription; }
- (void)setContentDescription:(NSString *)value { OrielEnsureAttributesState(self).contentDescription = value; }

- (NSArray<NSString *> *)keywords { return OrielAttributesState(self).keywords; }
- (void)setKeywords:(NSArray<NSString *> *)value { OrielEnsureAttributesState(self).keywords = value; }

- (NSData *)thumbnailData { return OrielAttributesState(self).thumbnailData; }
- (void)setThumbnailData:(NSData *)value { OrielEnsureAttributesState(self).thumbnailData = value; }

- (NSDate *)contentCreationDate { return OrielAttributesState(self).contentCreationDate; }
- (void)setContentCreationDate:(NSDate *)value { OrielEnsureAttributesState(self).contentCreationDate = value; }

- (NSDate *)contentModificationDate { return OrielAttributesState(self).contentModificationDate; }
- (void)setContentModificationDate:(NSDate *)value { OrielEnsureAttributesState(self).contentModificationDate = value; }

- (NSNumber *)fileSize { return OrielAttributesState(self).fileSize; }
- (void)setFileSize:(NSNumber *)value { OrielEnsureAttributesState(self).fileSize = value; }
@end

@interface OrielCSSearchableItemState : NSObject {
    CSSearchableItemAttributeSet *_attributes;
}
@property(retain) CSSearchableItemAttributeSet *attributes;
@end

@implementation OrielCSSearchableItemState
@synthesize attributes = _attributes;

- (void)dealloc {
    [_attributes release];
    [super dealloc];
}
@end

static unsigned char OrielItemStateKey;

static OrielCSSearchableItemState *OrielItemState(CSSearchableItem *item) {
    return objc_getAssociatedObject(item, &OrielItemStateKey);
}

@interface CSSearchableItem (OrielItemStorage) <NSCopying>
@end

@implementation CSSearchableItem (OrielItemStorage)
- (instancetype)initWithUniqueIdentifier:(NSString *)uniqueIdentifier
                        domainIdentifier:(NSString *)domainIdentifier
                            attributeSet:(CSSearchableItemAttributeSet *)attributes {
    if ((self = [super init])) {
        OrielCSSearchableItemState *state = [[OrielCSSearchableItemState alloc] init];
        state.attributes = attributes;
        objc_setAssociatedObject(self, &OrielItemStateKey, state, OBJC_ASSOCIATION_RETAIN);
        [state release];

        // Native items sharing attributes also share their identifiers. A nil
        // domain leaves existing metadata unchanged; a nil ID generates a UUID.
        OrielCSSearchableAttributesState *metadata = OrielEnsureAttributesState(attributes);
        metadata.uniqueIdentifier = uniqueIdentifier ?: [[NSUUID UUID] UUIDString];
        if (domainIdentifier != nil) {
            metadata.domainIdentifier = domainIdentifier;
        }
    }
    return self;
}

- (CSSearchableItemAttributeSet *)attributeSet { return OrielItemState(self).attributes; }

- (BOOL)isUpdate { return OrielAttributesState(self.attributeSet).isUpdate; }
- (void)setIsUpdate:(BOOL)value { OrielEnsureAttributesState(self.attributeSet).isUpdate = value; }

- (NSString *)uniqueIdentifier { return OrielAttributesState(self.attributeSet).uniqueIdentifier; }
- (void)setUniqueIdentifier:(NSString *)value { OrielEnsureAttributesState(self.attributeSet).uniqueIdentifier = value; }

- (NSString *)domainIdentifier { return OrielAttributesState(self.attributeSet).domainIdentifier; }
- (void)setDomainIdentifier:(NSString *)value { OrielEnsureAttributesState(self.attributeSet).domainIdentifier = value; }

- (id)copyWithZone:(NSZone *)zone {
    CSSearchableItemAttributeSet *attributes = [self.attributeSet copyWithZone:zone];
    CSSearchableItem *copy = [[[self class] allocWithZone:zone] initWithUniqueIdentifier:self.uniqueIdentifier
                                                                    domainIdentifier:self.domainIdentifier
                                                                        attributeSet:attributes];
    [attributes release];
    return copy;
}
@end
