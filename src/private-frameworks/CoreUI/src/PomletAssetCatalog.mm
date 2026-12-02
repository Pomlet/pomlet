#import "../include/CoreUI/PomletAssetCatalog.h"
#include "../AssetCatalog/CheckedCatalog.h"

#include <algorithm>
#include <cstring>
#include <utility>
#include <sys/stat.h>

NSString* const PomletAssetCatalogErrorDomain = @"org.pomlet.CoreUI.AssetCatalog";

namespace {

const NSUInteger archiveLimit = 64 * 1024 * 1024;

void setError(NSError** error, PomletAssetCatalogError code)
{
    if (error)
        *error = [NSError errorWithDomain:PomletAssetCatalogErrorDomain code:code userInfo:nil];
}

PomletAssetCatalogError mappedError(car::CatalogError error)
{
    switch (error) {
    case car::CatalogError::InvalidArgument: return PomletAssetCatalogInvalidArgument;
    case car::CatalogError::NotCatalog: return PomletAssetCatalogNotCatalog;
    case car::CatalogError::NotFound: return PomletAssetCatalogNotFound;
    case car::CatalogError::Malformed: return PomletAssetCatalogMalformed;
    case car::CatalogError::Unsupported: return PomletAssetCatalogUnsupported;
    case car::CatalogError::AmbiguousVariant: return PomletAssetCatalogAmbiguousVariant;
    case car::CatalogError::LimitExceeded: return PomletAssetCatalogLimitExceeded;
    case car::CatalogError::DecodeFailed: return PomletAssetCatalogDecodeFailed;
    case car::CatalogError::None: return PomletAssetCatalogMalformed;
    }
    return PomletAssetCatalogMalformed;
}

NSDictionary* fingerprint(const struct stat& status, NSError** error)
{
    if (!S_ISREG(status.st_mode) || status.st_size < 0) {
        setError(error, PomletAssetCatalogIO);
        return nil;
    }

    if (uint64_t(status.st_size) > archiveLimit) {
        setError(error, PomletAssetCatalogLimitExceeded);
        return nil;
    }

    return @{ @"device":@(uint64_t(status.st_dev)), @"inode":@(uint64_t(status.st_ino)),
        @"size":@(uint64_t(status.st_size)),
        @"modifiedSeconds":@(int64_t(status.st_mtimespec.tv_sec)),
        @"modifiedNanoseconds":@(int64_t(status.st_mtimespec.tv_nsec)),
        @"changedSeconds":@(int64_t(status.st_ctimespec.tv_sec)),
        @"changedNanoseconds":@(int64_t(status.st_ctimespec.tv_nsec)) };
}

NSDictionary* fingerprint(NSURL* url, NSError** error)
{
    if (!url || ![url isFileURL]) {
        setError(error, PomletAssetCatalogInvalidArgument);
        return nil;
    }

    struct stat status;
    if (stat([[url path] fileSystemRepresentation], &status) != 0) {
        setError(error, PomletAssetCatalogIO);
        return nil;
    }
    return fingerprint(status, error);
}

NSDictionary* fingerprint(NSFileHandle* handle, NSError** error)
{
    struct stat status;
    if (fstat([handle fileDescriptor], &status) != 0) {
        setError(error, PomletAssetCatalogIO);
        return nil;
    }
    return fingerprint(status, error);
}

CGImageRef createImage(const car::RasterRepresentation& representation, NSError** error)
{
    const auto& bitmap = representation.bitmap;
    const size_t channels = size_t(bitmap.format);
    std::vector<uint8_t> bytes = bitmap.pixels;
    if (bitmap.format == car::RasterFormat::BGRA8) {
        for (size_t offset = 0; offset < bytes.size(); offset += 4)
            std::swap(bytes[offset], bytes[offset + 2]);
    }

    CFStringRef name = representation.colorSpace == car::RasterColorSpace::SRGB ?
        kCGColorSpaceSRGB : kCGColorSpaceGenericGrayGamma2_2;
    CGColorSpaceRef space = CGColorSpaceCreateWithName(name);
    if (!space) {
        setError(error, PomletAssetCatalogUnsupported);
        return NULL;
    }

    CFDataRef data = CFDataCreate(kCFAllocatorDefault, bytes.data(), bytes.size());
    CGDataProviderRef provider = data ? CGDataProviderCreateWithCFData(data) : NULL;
    if (!provider) {
        if (data)
            CFRelease(data);
        CGColorSpaceRelease(space);
        setError(error, PomletAssetCatalogDecodeFailed);
        return NULL;
    }

    bool opaqueGray = bitmap.format == car::RasterFormat::GA8;
    for (size_t offset = 1; opaqueGray && offset < bytes.size(); offset += 2)
        opaqueGray = bytes[offset] == 255;

    // Opaque gray pairs can discard alpha; other samples preserve premultiplied alpha.
    const CGBitmapInfo info = opaqueGray ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast;
    CGImageRef image = CGImageCreate(bitmap.geometry.width, bitmap.geometry.height,
        8, channels * 8, size_t(bitmap.geometry.width) * channels, space, info,
        provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CFRelease(data);
    CGColorSpaceRelease(space);
    if (!image)
        setError(error, PomletAssetCatalogDecodeFailed);

    return image;
}

}

@interface PomletCatalogRepresentation ()
- (instancetype)initWithImage:(CGImageRef)image pointSize:(CGSize)size scale:(CGFloat)scale;
@end

@implementation PomletCatalogRepresentation

- (instancetype)initWithImage:(CGImageRef)image pointSize:(CGSize)size scale:(CGFloat)scale
{
    if ((self = [super init])) {
        _image = CGImageRetain(image);
        _pointSize = size;
        _scale = scale;
    }
    return self;
}

- (void)dealloc
{
    CGImageRelease(_image);
    [super dealloc];
}

- (CGImageRef)image { return _image; }
- (CGSize)pointSize { return _pointSize; }
- (CGFloat)scale { return _scale; }

@end

struct PomletAssetCatalogStorage {
    NSURL* url;
    NSDictionary* fingerprint;
    std::unique_ptr<car::CheckedCatalog> reader;

    PomletAssetCatalogStorage(NSURL* source, NSDictionary* identity,
        std::unique_ptr<car::CheckedCatalog> catalog)
        : url([source copy]), fingerprint([identity copy]), reader(std::move(catalog))
    {
    }

    ~PomletAssetCatalogStorage()
    {
        [fingerprint release];
        [url release];
    }
};

@implementation PomletAssetCatalog

+ (instancetype)catalogAtURL:(NSURL*)url error:(NSError**)error
{
    NSDictionary* before = fingerprint(url, error);
    if (!before)
        return nil;

    NSFileHandle* handle = [NSFileHandle fileHandleForReadingAtPath:[url path]];
    if (!handle) {
        setError(error, PomletAssetCatalogIO);
        return nil;
    }

    NSData* snapshot = nil;
    NSDictionary* opened = nil;
    NSDictionary* completed = nil;
    @try {
        opened = fingerprint(handle, error);
        if (opened && [before isEqualToDictionary:opened]) {
            snapshot = [handle readDataOfLength:archiveLimit + 1];
            completed = fingerprint(handle, error);
        } else if (opened) {
            setError(error, PomletAssetCatalogChangedDuringRead);
        }
    } @catch (NSException* exception) {
        (void)exception;
        setError(error, PomletAssetCatalogIO);
        snapshot = nil;
    } @finally {
        @try {
            [handle closeFile];
        } @catch (NSException* exception) {
            (void)exception;
            setError(error, PomletAssetCatalogIO);
            snapshot = nil;
        }
    }
    if (!snapshot || !completed)
        return nil;

    NSDictionary* after = fingerprint(url, error);
    if (!after)
        return nil;

    if (![before isEqualToDictionary:after] || ![opened isEqualToDictionary:completed] ||
        [snapshot length] != [[before objectForKey:@"size"] unsignedLongLongValue]) {
        setError(error, PomletAssetCatalogChangedDuringRead);
        return nil;
    }

    const uint8_t* bytes = static_cast<const uint8_t*>([snapshot bytes]);
    std::vector<uint8_t> owned;
    if ([snapshot length])
        owned.assign(bytes, bytes + [snapshot length]);
    car::CatalogError parseError;
    auto reader = car::CheckedCatalog::Open(std::move(owned), &parseError);
    if (!reader) {
        setError(error, mappedError(parseError));
        return nil;
    }

    PomletAssetCatalog* result = [[self alloc] init];
    if (!result) {
        setError(error, PomletAssetCatalogDecodeFailed);
        return nil;
    }
    result->_storage = new PomletAssetCatalogStorage(url, before, std::move(reader));
    if (error)
        *error = nil;

    return [result autorelease];
}

- (void)dealloc
{
    delete _storage;
    [super dealloc];
}

- (BOOL)matchesFileAtURL:(NSURL*)url
{
    @synchronized(self) {
        return _storage && [_storage->url isEqual:url] &&
            [_storage->fingerprint isEqualToDictionary:fingerprint(url, NULL)];
    }
}

- (PomletCatalogRepresentation*)representationNamed:(NSString*)name
                                  scaleHundredths:(NSUInteger)scale
                                           error:(NSError**)error
{
    @synchronized(self) {
        const char* utf8 = [name UTF8String];
        const NSUInteger byteCount = [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (!_storage || !utf8 || !byteCount || byteCount > 1024 ||
            strnlen(utf8, byteCount) != byteCount || scale > UINT32_MAX) {
            setError(error, PomletAssetCatalogInvalidArgument);
            return nil;
        }

        car::RasterRepresentation raster;
        car::CatalogError parseError;
        if (!_storage->reader->representationNamed(std::string(utf8, byteCount), uint32_t(scale), &raster, &parseError)) {
            setError(error, mappedError(parseError));
            return nil;
        }

        CGImageRef image = createImage(raster, error);
        if (!image)
            return nil;

        const CGFloat factor = CGFloat(raster.scaleHundredths) / 100;
        const CGSize pointSize = CGSizeMake(CGFloat(raster.bitmap.geometry.width) / factor,
            CGFloat(raster.bitmap.geometry.height) / factor);
        PomletCatalogRepresentation* result = [[PomletCatalogRepresentation alloc]
            initWithImage:image pointSize:pointSize scale:factor];
        CGImageRelease(image);
        if (error)
            *error = nil;

        return [result autorelease];
    }
}

- (CGColorRef)copyColorNamed:(NSString*)name
                    appearance:(PomletCatalogColorAppearance)appearance
                         error:(NSError**)error
{
    @synchronized(self) {
        const char* utf8 = [name UTF8String];
        const NSUInteger byteCount = [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (!_storage || !utf8 || !byteCount || byteCount > 1024 ||
            strnlen(utf8, byteCount) != byteCount) {
            setError(error, PomletAssetCatalogInvalidArgument);
            return NULL;
        }

        if (appearance != PomletCatalogColorAppearanceDefault &&
            appearance != PomletCatalogColorAppearanceDarkAqua) {
            setError(error, PomletAssetCatalogUnsupported);
            return NULL;
        }
        const car::NamedColorAppearance selection = appearance == PomletCatalogColorAppearanceDarkAqua ?
            car::NamedColorAppearance::DarkAqua : car::NamedColorAppearance::Default;
        car::NamedColor color;
        car::CatalogError parseError;
        if (!_storage->reader->colorNamed(std::string(utf8, byteCount), selection, &color, &parseError)) {
            setError(error, mappedError(parseError));
            return NULL;
        }

        if (color.colorSpace != car::NamedColorSpace::SRGB) {
            setError(error, PomletAssetCatalogUnsupported);
            return NULL;
        }
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        if (!space) {
            setError(error, PomletAssetCatalogUnsupported);
            return NULL;
        }
        const CGFloat components[] = { CGFloat(color.components[0]), CGFloat(color.components[1]),
            CGFloat(color.components[2]), CGFloat(color.components[3]) };
        CGColorRef result = CGColorCreate(space, components);
        CGColorSpaceRelease(space);
        if (!result) {
            setError(error, PomletAssetCatalogDecodeFailed);
            return NULL;
        }
        if (error)
            *error = nil;

        return result;
    }
}

@end
