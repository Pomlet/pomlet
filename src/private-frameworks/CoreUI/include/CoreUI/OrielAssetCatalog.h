#ifndef ORIEL_ASSET_CATALOG_H
#define ORIEL_ASSET_CATALOG_H

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

FOUNDATION_EXPORT __attribute__((visibility("default"))) NSString* const OrielAssetCatalogErrorDomain;

typedef NS_ENUM(NSInteger, OrielAssetCatalogError) {
    OrielAssetCatalogInvalidArgument = 1,
    OrielAssetCatalogIO,
    OrielAssetCatalogNotCatalog,
    OrielAssetCatalogNotFound,
    OrielAssetCatalogMalformed,
    OrielAssetCatalogUnsupported,
    OrielAssetCatalogAmbiguousVariant,
    OrielAssetCatalogLimitExceeded,
    OrielAssetCatalogDecodeFailed,
    OrielAssetCatalogChangedDuringRead
};

// The representation owns its CGImage; the getter returns a borrowed reference.
__attribute__((visibility("default")))
@interface OrielCatalogRepresentation : NSObject {
@private
    CGImageRef _image;
    CGSize _pointSize;
    CGFloat _scale;
}
@property(nonatomic, readonly) CGImageRef image;
@property(nonatomic, readonly) CGSize pointSize;
@property(nonatomic, readonly) CGFloat scale;
@end

typedef NS_ENUM(NSInteger, OrielCatalogColorAppearance) {
    OrielCatalogColorAppearanceDefault,
    OrielCatalogColorAppearanceDarkAqua
};

// Private runtime API. Catalog snapshots are immutable; calls serialize reader access.
typedef struct OrielAssetCatalogStorage OrielAssetCatalogStorage;

__attribute__((visibility("default")))
@interface OrielAssetCatalog : NSObject {
@private
    OrielAssetCatalogStorage* _storage;
}
+ (instancetype)catalogAtURL:(NSURL*)url error:(NSError**)error;
- (BOOL)matchesFileAtURL:(NSURL*)url;
// Caller owns the immutable color; unsupported or ambiguous variants return NULL.
- (CGColorRef)copyColorNamed:(NSString*)name
                    appearance:(OrielCatalogColorAppearance)appearance
                         error:(NSError**)error CF_RETURNS_RETAINED;
- (OrielCatalogRepresentation*)representationNamed:(NSString*)name
                                  scaleHundredths:(NSUInteger)scale
                                           error:(NSError**)error;
@end

#endif
