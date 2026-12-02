#ifndef POMLET_ASSET_CATALOG_H
#define POMLET_ASSET_CATALOG_H

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

FOUNDATION_EXPORT __attribute__((visibility("default"))) NSString* const PomletAssetCatalogErrorDomain;

typedef NS_ENUM(NSInteger, PomletAssetCatalogError) {
    PomletAssetCatalogInvalidArgument = 1,
    PomletAssetCatalogIO,
    PomletAssetCatalogNotCatalog,
    PomletAssetCatalogNotFound,
    PomletAssetCatalogMalformed,
    PomletAssetCatalogUnsupported,
    PomletAssetCatalogAmbiguousVariant,
    PomletAssetCatalogLimitExceeded,
    PomletAssetCatalogDecodeFailed,
    PomletAssetCatalogChangedDuringRead
};

// The representation owns its CGImage; the getter returns a borrowed reference.
__attribute__((visibility("default")))
@interface PomletCatalogRepresentation : NSObject {
@private
    CGImageRef _image;
    CGSize _pointSize;
    CGFloat _scale;
}
@property(nonatomic, readonly) CGImageRef image;
@property(nonatomic, readonly) CGSize pointSize;
@property(nonatomic, readonly) CGFloat scale;
@end

typedef NS_ENUM(NSInteger, PomletCatalogColorAppearance) {
    PomletCatalogColorAppearanceDefault,
    PomletCatalogColorAppearanceDarkAqua
};

// Private runtime API. Catalog snapshots are immutable; calls serialize reader access.
typedef struct PomletAssetCatalogStorage PomletAssetCatalogStorage;

__attribute__((visibility("default")))
@interface PomletAssetCatalog : NSObject {
@private
    PomletAssetCatalogStorage* _storage;
}
+ (instancetype)catalogAtURL:(NSURL*)url error:(NSError**)error;
- (BOOL)matchesFileAtURL:(NSURL*)url;
// Caller owns the immutable color; unsupported or ambiguous variants return NULL.
- (CGColorRef)copyColorNamed:(NSString*)name
                    appearance:(PomletCatalogColorAppearance)appearance
                         error:(NSError**)error CF_RETURNS_RETAINED;
- (PomletCatalogRepresentation*)representationNamed:(NSString*)name
                                  scaleHundredths:(NSUInteger)scale
                                           error:(NSError**)error;
@end

#endif
