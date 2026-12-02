#ifndef POMLET_CAR_LOSSLESS_BITMAP_H
#define POMLET_CAR_LOSSLESS_BITMAP_H

#include <cstddef>
#include <cstdint>
#include <vector>

// CoreUI exports the codec to AppKit's NSAssetCatalog.
#define POMLET_CAR_EXPORT __attribute__((visibility("default")))

namespace car {

enum class LosslessError {
    None, InvalidArgument, Truncated, Malformed, Unsupported,
    LimitExceeded, DecodeFailed
};

enum class RasterFormat { GA8 = 2, BGRA8 = 4 };

struct BitmapGeometry {
    uint32_t width;
    uint32_t height;
};

struct BottomOriginRect {
    uint32_t x;
    uint32_t y;
    uint32_t width;
    uint32_t height;
};

struct DecodedBitmap {
    BitmapGeometry geometry;
    RasterFormat format;
    std::vector<uint8_t> pixels;
};

// Consumes only the CELM body, excluding its outer 16-byte MLEC header.
// Failure leaves output unchanged. Successful pixels own top-first rows.
POMLET_CAR_EXPORT bool DecodeLosslessDmp2(const uint8_t* bytes, size_t byteCount,
    BitmapGeometry expectedGeometry, RasterFormat expectedFormat,
    DecodedBitmap* output, LosslessError* error);

// Checked single-stream methods 2 (predictor), 3 (lossless) and 4 (BGRA palette).
POMLET_CAR_EXPORT bool DecodeDmp2(const uint8_t* bytes, size_t byteCount,
    BitmapGeometry expectedGeometry, RasterFormat expectedFormat,
    DecodedBitmap* output, LosslessError* error);

POMLET_CAR_EXPORT bool CropBottomOrigin(const DecodedBitmap& atlas, BottomOriginRect rectangle,
    DecodedBitmap* output, LosslessError* error);

}

#endif
