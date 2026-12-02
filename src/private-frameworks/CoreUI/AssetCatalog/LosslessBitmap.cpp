// C++ facade over the Rust dmp2 decoder.
#include "LosslessBitmap.h"

#include "pomlet_asset_catalog.h"

namespace car {

namespace {

bool finish(uint32_t status, pomlet_car_raster* raster, DecodedBitmap* output, LosslessError* error)
{
    if (status != 0) {
        *error = LosslessError(status);
        return false;
    }

    output->geometry = {raster->width, raster->height};
    output->format = RasterFormat(raster->format);
    output->pixels.assign(raster->pixels, raster->pixels + raster->length);
    pomlet_car_raster_free(raster);
    *error = LosslessError::None;
    return true;
}

bool decode(const uint8_t* bytes, size_t byteCount, BitmapGeometry geometry,
    RasterFormat format, bool allMethods, DecodedBitmap* output, LosslessError* error)
{
    LosslessError ignored;
    if (!error)
        error = &ignored;
    if (!output) {
        *error = LosslessError::InvalidArgument;
        return false;
    }

    pomlet_car_raster raster;
    uint32_t status = pomlet_car_decode_dmp2(bytes, byteCount, geometry.width, geometry.height,
        uint32_t(format), allMethods, &raster);
    return finish(status, &raster, output, error);
}

}

bool DecodeLosslessDmp2(const uint8_t* bytes, size_t byteCount, BitmapGeometry expectedGeometry,
    RasterFormat expectedFormat, DecodedBitmap* output, LosslessError* error)
{
    return decode(bytes, byteCount, expectedGeometry, expectedFormat, false, output, error);
}

bool DecodeDmp2(const uint8_t* bytes, size_t byteCount, BitmapGeometry expectedGeometry,
    RasterFormat expectedFormat, DecodedBitmap* output, LosslessError* error)
{
    return decode(bytes, byteCount, expectedGeometry, expectedFormat, true, output, error);
}

bool CropBottomOrigin(const DecodedBitmap& atlas, BottomOriginRect rectangle,
    DecodedBitmap* output, LosslessError* error)
{
    LosslessError ignored;
    if (!error)
        error = &ignored;
    if (!output) {
        *error = LosslessError::InvalidArgument;
        return false;
    }

    pomlet_car_raster raster;
    pomlet_car_rect rect = {rectangle.x, rectangle.y, rectangle.width, rectangle.height};
    uint32_t status = pomlet_car_crop(atlas.pixels.data(), atlas.pixels.size(), atlas.geometry.width,
        atlas.geometry.height, uint32_t(atlas.format), rect, &raster);
    return finish(status, &raster, output, error);
}

}
