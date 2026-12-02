#ifndef POMLET_CHECKED_CATALOG_H
#define POMLET_CHECKED_CATALOG_H

#include "LosslessBitmap.h"

#include <memory>
#include <string>
#include <vector>

namespace car {

enum class CatalogError {
    None, InvalidArgument, NotCatalog, NotFound, Malformed,
    Unsupported, AmbiguousVariant, LimitExceeded, DecodeFailed
};

enum class RasterColorSpace { SRGB, GenericGrayGamma22 };

enum class NamedColorSpace { SRGB };
enum class NamedColorAppearance { Default, DarkAqua };

struct NamedColor {
    NamedColorSpace colorSpace;
    double components[4];
};

struct RasterRepresentation {
    uint32_t scaleHundredths;
    RasterColorSpace colorSpace;
    DecodedBitmap bitmap;
};

class CheckedCatalog {
public:
    static std::unique_ptr<CheckedCatalog> Open(
        std::vector<uint8_t> immutableArchive, CatalogError* error);
    ~CheckedCatalog();

    // Serialized caller access; outputs own their bytes and survive catalog teardown.
    // Failure leaves output unchanged. Exact facet names; checked appearance selection.
    bool colorNamed(const std::string& utf8Name, NamedColor* output, CatalogError* error);
    bool colorNamed(const std::string& utf8Name, NamedColorAppearance appearance,
        NamedColor* output, CatalogError* error);

    // Only default or sole unambiguous 1x/2x raster families.
    bool representationsNamed(const std::string& utf8Name,
        std::vector<RasterRepresentation>* output, CatalogError* error);
    bool representationNamed(const std::string& utf8Name, uint32_t scaleHundredths,
        RasterRepresentation* output, CatalogError* error);

private:
    struct Impl;
    explicit CheckedCatalog(std::unique_ptr<Impl> impl);
    std::unique_ptr<Impl> impl_;
};

}

#endif
