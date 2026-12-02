// C++ facade over the Rust catalog reader.
#include "CheckedCatalog.h"

#include "pomlet_asset_catalog.h"

namespace car {

struct CheckedCatalog::Impl {
    pomlet_car_catalog* catalog;

    ~Impl() { pomlet_car_free(catalog); }
};

namespace {

bool fail(CatalogError* error, uint32_t status)
{
    if (error)
        *error = CatalogError(status);
    return false;
}

bool succeed(CatalogError* error)
{
    if (error)
        *error = CatalogError::None;
    return true;
}

// Moves the pixels into C++ ownership.
RasterRepresentation adopt(pomlet_car_raster* raster)
{
    RasterRepresentation representation;
    representation.scaleHundredths = raster->scale_hundredths;
    representation.bitmap.geometry = {raster->width, raster->height};
    representation.bitmap.format = RasterFormat(raster->format);
    representation.colorSpace = representation.bitmap.format == RasterFormat::GA8
        ? RasterColorSpace::GenericGrayGamma22 : RasterColorSpace::SRGB;
    representation.bitmap.pixels.assign(raster->pixels, raster->pixels + raster->length);
    pomlet_car_raster_free(raster);
    return representation;
}

}

CheckedCatalog::CheckedCatalog(std::unique_ptr<Impl> impl) : impl_(std::move(impl)) {}

CheckedCatalog::~CheckedCatalog() = default;

std::unique_ptr<CheckedCatalog> CheckedCatalog::Open(std::vector<uint8_t> immutableArchive,
    CatalogError* error)
{
    pomlet_car_catalog* catalog;
    uint32_t status = pomlet_car_open(immutableArchive.data(), immutableArchive.size(), &catalog);
    if (status != 0) {
        fail(error, status);
        return nullptr;
    }

    std::unique_ptr<Impl> impl(new Impl{catalog});
    succeed(error);
    return std::unique_ptr<CheckedCatalog>(new CheckedCatalog(std::move(impl)));
}

bool CheckedCatalog::colorNamed(const std::string& utf8Name, NamedColor* output,
    CatalogError* error)
{
    return colorNamed(utf8Name, NamedColorAppearance::Default, output, error);
}

bool CheckedCatalog::colorNamed(const std::string& utf8Name, NamedColorAppearance appearance,
    NamedColor* output, CatalogError* error)
{
    bool dark = appearance == NamedColorAppearance::DarkAqua;
    if (!output || (!dark && appearance != NamedColorAppearance::Default))
        return fail(error, uint32_t(CatalogError::InvalidArgument));

    double components[4];
    uint32_t status = pomlet_car_color(impl_->catalog, utf8Name.data(), utf8Name.size(), dark,
        components);
    if (status != 0)
        return fail(error, status);

    output->colorSpace = NamedColorSpace::SRGB;
    for (int i = 0; i < 4; ++i)
        output->components[i] = components[i];
    return succeed(error);
}

bool CheckedCatalog::representationsNamed(const std::string& utf8Name,
    std::vector<RasterRepresentation>* output, CatalogError* error)
{
    if (!output)
        return fail(error, uint32_t(CatalogError::InvalidArgument));

    pomlet_car_raster rasters[2];
    size_t count;
    uint32_t status = pomlet_car_representations(impl_->catalog, utf8Name.data(), utf8Name.size(),
        rasters, &count);
    if (status != 0)
        return fail(error, status);

    std::vector<RasterRepresentation> representations;
    for (size_t i = 0; i < count; ++i)
        representations.push_back(adopt(&rasters[i]));
    *output = std::move(representations);
    return succeed(error);
}

bool CheckedCatalog::representationNamed(const std::string& utf8Name, uint32_t scaleHundredths,
    RasterRepresentation* output, CatalogError* error)
{
    if (!output)
        return fail(error, uint32_t(CatalogError::InvalidArgument));

    pomlet_car_raster raster;
    uint32_t status = pomlet_car_representation(impl_->catalog, utf8Name.data(), utf8Name.size(),
        scaleHundredths, &raster);
    if (status != 0)
        return fail(error, status);

    *output = adopt(&raster);
    return succeed(error);
}

}
