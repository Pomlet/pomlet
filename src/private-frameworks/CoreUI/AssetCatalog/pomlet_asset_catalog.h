// C ABI of the Rust asset catalog reader in src/.
// Functions return 0 or an error code and write outputs only on success.
#ifndef POMLET_ASSET_CATALOG_C_H
#define POMLET_ASSET_CATALOG_C_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct pomlet_car_catalog pomlet_car_catalog;

// Owned pixels; release with pomlet_car_raster_free.
typedef struct {
    uint32_t scale_hundredths;
    uint32_t format;
    uint32_t width;
    uint32_t height;
    uint8_t* pixels;
    size_t length;
} pomlet_car_raster;

typedef struct {
    uint32_t x;
    uint32_t y;
    uint32_t width;
    uint32_t height;
} pomlet_car_rect;

// Catalog errors match car::CatalogError.
uint32_t pomlet_car_open(const uint8_t* archive, size_t length, pomlet_car_catalog** output);
void pomlet_car_free(pomlet_car_catalog* catalog);
uint32_t pomlet_car_color(const pomlet_car_catalog* catalog, const char* name, size_t length,
    bool dark, double output[4]);
uint32_t pomlet_car_representations(pomlet_car_catalog* catalog, const char* name, size_t length,
    pomlet_car_raster output[2], size_t* count);
uint32_t pomlet_car_representation(pomlet_car_catalog* catalog, const char* name, size_t length,
    uint32_t scale_hundredths, pomlet_car_raster* output);
void pomlet_car_raster_free(pomlet_car_raster* raster);

// Bitmap errors match car::LosslessError.
uint32_t pomlet_car_decode_dmp2(const uint8_t* body, size_t length, uint32_t width,
    uint32_t height, uint32_t channels, bool all_methods, pomlet_car_raster* output);
uint32_t pomlet_car_crop(const uint8_t* pixels, size_t length, uint32_t width, uint32_t height,
    uint32_t channels, pomlet_car_rect rect, pomlet_car_raster* output);

#ifdef __cplusplus
}
#endif

#endif
