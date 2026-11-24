#include "CheckedCatalog.h"
#include "lzfse.h"

#include <bom/bom.h>
#include <bom/bom_format.h>
#include <car/car_format.h>

#include <algorithm>
#include <cassert>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <limits>

using namespace car;

static void put16(std::vector<uint8_t>& bytes, size_t offset, uint16_t value)
{
    bytes[offset] = uint8_t(value);
    bytes[offset + 1] = uint8_t(value >> 8);
}

static void put32(std::vector<uint8_t>& bytes, size_t offset, uint32_t value)
{
    for (unsigned i = 0; i < 4; ++i)
        bytes[offset + i] = uint8_t(value >> (i * 8));
}

static uint32_t big32(const uint8_t* bytes)
{
    return uint32_t(bytes[0]) << 24 | uint32_t(bytes[1]) << 16 |
        uint32_t(bytes[2]) << 8 | uint32_t(bytes[3]);
}

static void putBig32(std::vector<uint8_t>& bytes, size_t offset, uint32_t value)
{
    for (unsigned i = 0; i < 4; ++i)
        bytes[offset + i] = uint8_t(value >> ((3 - i) * 8));
}

struct Entry {
    std::vector<uint8_t> key;
    std::vector<uint8_t> value;
};

static std::vector<uint8_t> tuple(uint16_t element, uint16_t identifier, uint16_t scale)
{
    std::vector<uint8_t> key(6);
    put16(key, 0, element);
    put16(key, 2, identifier);
    put16(key, 4, scale);
    return key;
}

static std::vector<uint8_t> header(uint32_t width, uint32_t height,
    uint32_t scale, uint16_t layout, RasterFormat format)
{
    std::vector<uint8_t> value(sizeof(car_rendition_value));
    std::memcpy(value.data(), "ISTC", 4);
    put32(value, 4, 1);
    put32(value, 8, 16);
    put32(value, 12, width);
    put32(value, 16, height);
    put32(value, 20, scale * 100);
    put32(value, 24, format == RasterFormat::GA8 ?
        car_rendition_value_pixel_format_ga8 : car_rendition_value_pixel_format_argb);
    put32(value, 28, format == RasterFormat::GA8 ? 2 : 1);
    put16(value, 36, layout);
    put32(value, 172, 1);
    return value;
}

static Entry atlas(uint16_t identifier, uint16_t scale, RasterFormat format)
{
    const uint32_t width = 4 * scale;
    const size_t channels = size_t(format);
    std::vector<uint8_t> pixels(width * width * channels);
    for (size_t y = 0; y < width; ++y) {
        for (size_t x = 0; x < width; ++x) {
            for (size_t c = 0; c < channels; ++c)
                pixels[(y * width + x) * channels + c] = uint8_t(x * (c + 1) + y * 7);
        }
    }

    std::vector<uint8_t> encoded(pixels.size() * 2 + 256);
    const size_t count = lzfse_encode_buffer(encoded.data(), encoded.size(),
        pixels.data(), pixels.size(), nullptr);
    assert(count);
    encoded.resize(count);

    auto value = header(width, width, scale, 1004, format);
    const size_t payload = value.size();
    value.resize(payload + 48 + count);
    std::memcpy(value.data() + payload, "MLEC", 4);
    put32(value, payload + 8, 11);
    put32(value, payload + 12, uint32_t(32 + count));
    put32(value, payload + 16, 1);
    put32(value, payload + 20, uint32_t(channels));
    put32(value, payload + 24, uint32_t(16 + count));
    std::memcpy(value.data() + payload + 32, "dmp2", 4);
    value[payload + 36] = 3;
    value[payload + 37] = 1;
    value[payload + 38] = 10;
    value[payload + 39] = uint8_t(channels);
    put16(value, payload + 40, uint16_t(width));
    put16(value, payload + 42, uint16_t(width));
    put32(value, payload + 44, uint32_t(count));
    std::copy(encoded.begin(), encoded.end(), value.begin() + payload + 48);
    put32(value, 180, uint32_t(value.size() - payload));

    return {tuple(0, identifier, scale), std::move(value)};
}

static Entry link(uint16_t atlasIdentifier, uint16_t scale, RasterFormat format)
{
    auto value = header(2 * scale, 2 * scale, scale, 1003, format);
    const size_t info = value.size();
    value.resize(info + 50);
    put32(value, 168, 50);
    put32(value, info, 1010);
    put32(value, info + 4, 42);
    std::memcpy(value.data() + info + 8, "KLNI", 4);
    put32(value, info + 16, scale);
    put32(value, info + 20, scale);
    put32(value, info + 24, 2 * scale);
    put32(value, info + 28, 2 * scale);
    put16(value, info + 32, 12);
    put16(value, info + 34, 12);
    put16(value, info + 38, 17);
    put16(value, info + 40, atlasIdentifier);
    put16(value, info + 42, 12);
    put16(value, info + 44, scale);

    return {tuple(42, 9, scale), std::move(value)};
}

static void writeTree(bom_context* context, const char* name, std::vector<Entry> entries)
{
    auto tree = bom_tree_alloc_empty(context, name);
    assert(tree);
    bom_tree_reserve(tree, entries.size());

    // Existing writer's front insertion preserves sorted keys.
    std::sort(entries.begin(), entries.end(), [](const Entry& a, const Entry& b) {
        return b.key < a.key;
    });
    for (const auto& entry : entries)
        bom_tree_add(tree, entry.key.data(), entry.key.size(), entry.value.data(), entry.value.size());

    bom_tree_free(tree);
}

static std::vector<uint8_t> synthetic(RasterFormat format, bool cycle = false)
{
    auto context = bom_alloc_empty(bom_context_memory(nullptr, 0));
    assert(context);
    std::vector<uint8_t> carHeader(sizeof(car_header));
    std::memcpy(carHeader.data(), "RATC", 4);
    put32(carHeader, 8, 17);
    put32(carHeader, 16, 4);
    bom_variable_add(context, "CARHEADER", int(bom_index_add(context, carHeader.data(), carHeader.size())));

    std::vector<uint8_t> keyFormat(sizeof(car_key_format) + 12);
    std::memcpy(keyFormat.data(), "tmfk", 4);
    put32(keyFormat, 8, 3);
    put32(keyFormat, 12, 1);
    put32(keyFormat, 16, 17);
    put32(keyFormat, 20, 12);
    bom_variable_add(context, "KEYFORMAT", int(bom_index_add(context, keyFormat.data(), keyFormat.size())));

    const char name[] = "owned.image";
    std::vector<uint8_t> facet(sizeof(car_facet_value) + 8);
    put16(facet, 4, 2);
    put16(facet, 6, 1);
    put16(facet, 8, 42);
    put16(facet, 10, 17);
    put16(facet, 12, 9);
    writeTree(context, "FACETKEYS", {{std::vector<uint8_t>(name, name + sizeof(name) - 1), facet}});
    Entry firstAtlas = cycle ? link(44, 1, format) : atlas(44, 1, format);
    firstAtlas.key = tuple(0, 44, 1);
    writeTree(context, "RENDITIONS", {firstAtlas, atlas(45, 2, format),
        link(44, 1, format), link(45, 2, format)});

    const auto memory = bom_memory(context);
    const uint8_t* first = static_cast<const uint8_t*>(memory->data);
    std::vector<uint8_t> archive(first, first + memory->size);
    bom_free(context);
    return archive;
}

struct Locations {
    size_t tree;
    size_t node;
    uint32_t nodeIndex;
    size_t firstKeyIndex;
    size_t link;
    size_t atlas;
    size_t keyFormat;
};

static Locations locations(const std::vector<uint8_t>& valid)
{
    // The fixture only inspects its own known-valid writer output here.
    auto context = bom_alloc_load(bom_context_memory(valid.data(), valid.size()));
    assert(context);
    const uint8_t* base = static_cast<const uint8_t*>(bom_memory(context)->data);
    auto tree = static_cast<const uint8_t*>(bom_index_get(context,
        uint32_t(bom_variable_get(context, "RENDITIONS")), nullptr));
    assert(tree);
    const uint32_t nodeIndex = big32(tree + 8);
    auto node = static_cast<const uint8_t*>(bom_index_get(context, nodeIndex, nullptr));
    assert(node);
    Locations result = {size_t(tree - base), size_t(node - base), nodeIndex,
        big32(node + sizeof(bom_tree_entry) + 4), 0, 0, 0};
    auto format = static_cast<const uint8_t*>(bom_index_get(context,
        uint32_t(bom_variable_get(context, "KEYFORMAT")), nullptr));
    assert(format);
    result.keyFormat = size_t(format - base);
    for (unsigned i = 0; i < 4; ++i) {
        auto value = static_cast<const uint8_t*>(bom_index_get(context,
            big32(node + sizeof(bom_tree_entry) + i * sizeof(bom_tree_entry_indexes)), nullptr));
        assert(value);
        const uint16_t layout = uint16_t(value[36]) | uint16_t(value[37]) << 8;
        if (layout == 1003 && !result.link)
            result.link = size_t(value - base);
        if (layout == 1004 && !result.atlas)
            result.atlas = size_t(value - base);
    }

    bom_free(context);
    assert(result.link && result.atlas);
    return result;
}

static void malformedControls(const std::vector<uint8_t>& bytes, RasterFormat format)
{
    const auto offsets = locations(bytes);
    CatalogError error;
    for (size_t offset : {offsets.tree + 16, offsets.node + 4, offsets.node + 8}) {
        auto malformed = bytes;
        putBig32(malformed, offset, UINT32_MAX);
        assert(!CheckedCatalog::Open(std::move(malformed), &error));
    }

    auto malformed = bytes;
    put32(malformed, offsets.keyFormat + 8, UINT32_MAX);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    put32(malformed, offsets.keyFormat + 16, 1); // duplicate KEYFORMAT identifier
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    const size_t variableOffset = big32(bytes.data() + 24);
    malformed[variableOffset + 8] = 255;
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    putBig32(malformed, variableOffset + 4, UINT32_MAX);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    putBig32(malformed, offsets.node + 4, offsets.nodeIndex);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    malformed[offsets.node + 2] = 255;
    malformed[offsets.node + 3] = 255;
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    const size_t indexOffset = big32(bytes.data() + 16);
    putBig32(malformed, indexOffset + 4 + offsets.firstKeyIndex * 8 + 4, 5);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    for (size_t i = 0; i < 8; ++i)
        std::swap(malformed[offsets.node + 12 + i], malformed[offsets.node + 20 + i]);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    put32(malformed, offsets.link + 168, UINT32_MAX);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    malformed = bytes;
    put32(malformed, offsets.link + 184 + 4, UINT32_MAX);
    assert(!CheckedCatalog::Open(std::move(malformed), &error));

    // These remain structurally valid BOMs; lookup must reject before decoding.
    for (size_t change = 0; change < 4; ++change) {
        malformed = bytes;
        if (change == 0)
            put32(malformed, offsets.link + 184 + 16, UINT32_MAX); // crop x
        if (change == 1)
            put16(malformed, offsets.link + 184 + 38, 12); // duplicate key ID
        if (change == 2)
            put16(malformed, offsets.link + 184 + 34, 7); // odd tuple length
        if (change == 3)
            malformed[offsets.atlas + 184 + 16 + 20] = 2; // unsupported predictor
        auto catalog = CheckedCatalog::Open(std::move(malformed), &error);
        assert(catalog);
        std::vector<RasterRepresentation> output;
        assert(!catalog->representationsNamed("owned.image", &output, &error));
        assert(output.empty());
    }

    auto catalog = CheckedCatalog::Open(synthetic(format, true), &error);
    assert(catalog);
    std::vector<RasterRepresentation> output;
    assert(!catalog->representationsNamed("owned.image", &output, &error));
    assert(error == CatalogError::Malformed && output.empty());
}

static void ownedControls(RasterFormat format)
{
    auto bytes = synthetic(format);
    CatalogError error;
    auto catalog = CheckedCatalog::Open(bytes, &error);
    if (!catalog)
        std::fprintf(stderr, "OWNED OPEN FAIL error=%u\n", unsigned(error));
    assert(catalog && error == CatalogError::None);
    bytes.clear();

    std::vector<RasterRepresentation> reps;
    assert(catalog->representationsNamed("owned.image", &reps, &error));
    assert(reps.size() == 2 && reps[0].scaleHundredths == 100 && reps[1].scaleHundredths == 200);
    const size_t channels = size_t(format);
    for (size_t index = 0; index < reps.size(); ++index) {
        const size_t scale = index + 1;
        const auto& bitmap = reps[index].bitmap;
        assert(bitmap.geometry.width == 2 * scale && bitmap.geometry.height == 2 * scale);
        for (size_t y = 0; y < 2 * scale; ++y) {
            for (size_t x = 0; x < 2 * scale; ++x) {
                for (size_t c = 0; c < channels; ++c)
                    assert(bitmap.pixels[(y * 2 * scale + x) * channels + c] ==
                        uint8_t((x + scale) * (c + 1) + (y + scale) * 7));
            }
        }
    }

    RasterRepresentation exact;
    assert(catalog->representationNamed("owned.image", 100, &exact, &error));
    assert(exact.bitmap.pixels == reps[0].bitmap.pixels);
    assert(catalog->representationNamed("owned.image", 200, &exact, &error));
    assert(exact.bitmap.pixels == reps[1].bitmap.pixels);
    assert(!catalog->representationNamed("owned.image", 150, &exact, &error));
    assert(error == CatalogError::InvalidArgument);

    auto before = reps[0].bitmap.pixels;
    assert(!catalog->representationsNamed("unknown.owned", &reps, &error));
    assert(error == CatalogError::NotFound && reps[0].bitmap.pixels == before);
    assert(catalog->representationsNamed("owned.image", &reps, &error));
    catalog.reset();
    assert(reps[0].bitmap.pixels == before);

    bytes = synthetic(format);
    malformedControls(bytes, format);
    auto malformed = bytes;
    malformed[0] ^= 1;
    assert(!CheckedCatalog::Open(std::move(malformed), &error));
    for (size_t offset : {size_t(16), size_t(20), size_t(24), size_t(28)}) {
        malformed = bytes;
        putBig32(malformed, offset, UINT32_MAX);
        assert(!CheckedCatalog::Open(std::move(malformed), &error));
    }

    const size_t indexOffset = big32(bytes.data() + 16);
    const size_t variableOffset = big32(bytes.data() + 24);
    for (size_t offset : {indexOffset, variableOffset}) {
        malformed = bytes;
        putBig32(malformed, offset, UINT32_MAX);
        assert(!CheckedCatalog::Open(std::move(malformed), &error));
    }

    for (size_t count = 0; count < bytes.size(); ++count) {
        std::vector<uint8_t> truncated(bytes.begin(), bytes.begin() + count);
        assert(!CheckedCatalog::Open(std::move(truncated), &error));
    }
}

static std::vector<uint8_t> read(const char* path)
{
    std::ifstream stream(path, std::ios::binary);
    assert(stream.good());
    return std::vector<uint8_t>(std::istreambuf_iterator<char>(stream), {});
}

static void vendorControls(int argc, char** argv)
{
    CatalogError error;
    auto catalog = CheckedCatalog::Open(read(argv[1]), &error);
    if (!catalog)
        std::fprintf(stderr, "FULL CATALOG OPEN FAIL error=%u\n", unsigned(error));
    assert(catalog);
    const uint32_t expectedSizes[] = {20, 18, 16};
    for (size_t i = 0; i < 3; ++i) {
        auto key = read(argv[2 + i]);
        assert(!key.empty());
        std::string name(reinterpret_cast<const char*>(key.data()), key.size());
        std::vector<RasterRepresentation> representations;
        const bool complete = catalog->representationsNamed(name, &representations, &error);
        const CatalogError allError = error;
        RasterRepresentation exact;
        if (!catalog->representationNamed(name, 100, &exact, &error))
            std::fprintf(stderr, "VENDOR 1X LOOKUP FAIL index=%zu error=%u\n", i, unsigned(error));
        assert(error == CatalogError::None);
        assert(complete && allError == CatalogError::None);
        assert(representations.size() == (i == 0 ? 1 : 2));
        assert(!representations.empty() && representations.front().scaleHundredths == 100);
        RasterRepresentation doubled;
        const bool twoX = catalog->representationNamed(name, 200, &doubled, &error);
        std::printf("VENDOR SCALE index=%zu allComplete=%u allError=%u twoX=%u twoXError=%u\n",
            i, unsigned(complete), unsigned(allError), unsigned(twoX), unsigned(error));
        if (i == 0) {
            assert(!twoX && error == CatalogError::NotFound);
        } else {
            assert(twoX && error == CatalogError::None);
            assert(doubled.bitmap.geometry.width == 2 * expectedSizes[i]);
            assert(doubled.bitmap.geometry.height == 2 * expectedSizes[i]);
            assert(doubled.bitmap.pixels == representations.back().bitmap.pixels);

            if (argc == 9) {
                auto nativePixels = doubled.bitmap.pixels;
                if (i == 1) {
                    for (size_t offset = 0; offset < nativePixels.size(); offset += 4)
                        std::swap(nativePixels[offset], nativePixels[offset + 2]);
                }

                assert(nativePixels == read(argv[6 + i]));
            }
        }
        for (const auto& representation : representations) {
            assert(uint64_t(representation.bitmap.geometry.width) * 100 ==
                uint64_t(expectedSizes[i]) * representation.scaleHundredths);
            assert(uint64_t(representation.bitmap.geometry.height) * 100 ==
                uint64_t(expectedSizes[i]) * representation.scaleHundredths);
        }

        auto pixels = representations.front().bitmap.pixels;
        if (i == 0) {
            assert(std::all_of(pixels.begin(), pixels.end(), [](uint8_t byte) { return byte == 0; }));
        } else {
            if (i == 1) {
                for (size_t offset = 0; offset < pixels.size(); offset += 4)
                    std::swap(pixels[offset], pixels[offset + 2]);
            }
            assert(pixels == read(argv[4 + i]));
        }
        std::printf("VENDOR PASS index=%zu representations=%zu logicalSize=%u native1x=%s\n",
            i, representations.size(), expectedSizes[i], i ? "exact" : "transparent");
    }
}

struct FamilyVariant {
    uint16_t trait;
    uint16_t scale;
    uint16_t element;
    bool unsupported;
    uint16_t pixelScale;
};

static std::vector<uint8_t> familyArchive(std::vector<FamilyVariant> variants)
{
    auto context = bom_alloc_empty(bom_context_memory(nullptr, 0));
    assert(context);
    std::vector<uint8_t> carHeader(sizeof(car_header));
    std::memcpy(carHeader.data(), "RATC", 4);
    put32(carHeader, 8, 17);
    put32(carHeader, 16, uint32_t(variants.size()));
    bom_variable_add(context, "CARHEADER", int(bom_index_add(context, carHeader.data(), carHeader.size())));

    std::vector<uint8_t> keyFormat(sizeof(car_key_format) + 16);
    std::memcpy(keyFormat.data(), "tmfk", 4);
    put32(keyFormat, 8, 4);
    for (size_t i = 0; i < 4; ++i)
        put32(keyFormat, 12 + i * 4, std::vector<uint32_t>{1, 17, 4, 12}[i]);
    bom_variable_add(context, "KEYFORMAT", int(bom_index_add(context, keyFormat.data(), keyFormat.size())));

    const char name[] = "owned.family";
    std::vector<uint8_t> facet(sizeof(car_facet_value) + 8);
    put16(facet, 4, 2);
    put16(facet, 6, 1);
    put16(facet, 8, 42);
    put16(facet, 10, 17);
    put16(facet, 12, 9);
    writeTree(context, "FACETKEYS", {{std::vector<uint8_t>(name, name + sizeof(name) - 1), facet}});

    std::vector<Entry> entries;
    for (const auto& variant : variants) {
        Entry value = atlas(9, variant.pixelScale ? variant.pixelScale : variant.scale, RasterFormat::GA8);
        put32(value.value, 20, variant.scale * 100);
        value.key.resize(8);
        put16(value.key, 0, variant.element);
        put16(value.key, 2, 9);
        put16(value.key, 4, variant.trait);
        put16(value.key, 6, variant.scale);
        if (variant.unsupported)
            value.value[184 + 16 + 20] = 99;
        entries.push_back(std::move(value));
    }
    writeTree(context, "RENDITIONS", std::move(entries));
    const auto memory = bom_memory(context);
    const auto first = static_cast<const uint8_t*>(memory->data);
    std::vector<uint8_t> archive(first, first + memory->size);
    bom_free(context);
    return archive;
}

static void familyControls()
{
    CatalogError error;
    auto unique = CheckedCatalog::Open(familyArchive({{5, 1, 42, false}, {5, 2, 42, false}}), &error);
    assert(unique);
    std::vector<RasterRepresentation> reps;
    assert(unique->representationsNamed("owned.family", &reps, &error));
    assert(reps.size() == 2 && reps[0].scaleHundredths == 100 && reps[1].scaleHundredths == 200);
    RasterRepresentation exact = reps[0];
    auto previous = exact.bitmap.pixels;

    auto defaults = CheckedCatalog::Open(familyArchive({{0, 2, 42, false}, {5, 1, 42, false}}), &error);
    assert(defaults);
    assert(!defaults->representationNamed("owned.family", 100, &exact, &error));
    assert(error == CatalogError::NotFound && exact.bitmap.pixels == previous);
    assert(defaults->representationNamed("owned.family", 200, &exact, &error));
    assert(exact.scaleHundredths == 200);

    for (auto variants : {std::vector<FamilyVariant>{{4, 1, 42, false}, {5, 2, 42, false}},
                         std::vector<FamilyVariant>{{4, 1, 42, false}, {5, 1, 42, false}}}) {
        auto ambiguous = CheckedCatalog::Open(familyArchive(variants), &error);
        assert(ambiguous);
        previous = exact.bitmap.pixels;
        assert(!ambiguous->representationNamed("owned.family", 100, &exact, &error));
        assert(error == CatalogError::AmbiguousVariant && exact.bitmap.pixels == previous);
        assert(!ambiguous->representationNamed("owned.family", 200, &exact, &error));
        assert(error == CatalogError::AmbiguousVariant && exact.bitmap.pixels == previous);
    }

    auto mismatch = CheckedCatalog::Open(familyArchive({{5, 1, 41, false}}), &error);
    assert(mismatch);
    assert(!mismatch->representationNamed("owned.family", 100, &exact, &error));
    assert(error == CatalogError::NotFound && exact.bitmap.pixels == previous);

    auto missingScale = CheckedCatalog::Open(familyArchive({{5, 2, 42, false}}), &error);
    assert(missingScale);
    assert(!missingScale->representationNamed("owned.family", 100, &exact, &error));
    assert(error == CatalogError::NotFound && exact.bitmap.pixels == previous);
    assert(missingScale->representationNamed("owned.family", 200, &exact, &error));

    auto failedDefault = CheckedCatalog::Open(familyArchive({{0, 1, 42, true}, {5, 1, 42, false}}), &error);
    assert(failedDefault);
    previous = exact.bitmap.pixels;
    assert(!failedDefault->representationNamed("owned.family", 100, &exact, &error));
    assert(error == CatalogError::Unsupported && exact.bitmap.pixels == previous);
    auto varying = CheckedCatalog::Open(familyArchive({{0, 1, 42, false, 1}, {0, 2, 42, false, 1}}), &error);
    assert(varying);
    assert(varying->representationsNamed("owned.family", &reps, &error));
    assert(reps.size() == 2 && reps[0].scaleHundredths == 100 && reps[1].scaleHundredths == 200);
    assert(reps[0].bitmap.geometry.width == 4 && reps[1].bitmap.geometry.width == 4);
    assert(reps[0].bitmap.geometry.height == 4 && reps[1].bitmap.geometry.height == 4);
    assert(reps[0].bitmap.pixels == reps[1].bitmap.pixels);
    std::puts("CATALOG VARYING GEOMETRY PASS independent per-scale pixel dimensions");

    std::puts("CATALOG FAMILY PASS unique default ambiguity cross-scale constraints failure-output");
}


static std::vector<uint8_t> colorValue(double red = 0.25)
{
    auto value = header(0, 0, 0, 1009, RasterFormat::BGRA8);
    put32(value, 8, 0);
    put32(value, 24, 0);
    put32(value, 28, 0);
    value.resize(184 + 48);
    put32(value, 180, 48);
    std::memcpy(value.data() + 184, "RLOC", 4);
    put32(value, 188, 1);
    put32(value, 192, 1);
    put32(value, 196, 4);
    const double components[] = {red, 0.5, 0.75, 0.625};
    for (size_t i = 0; i < 4; ++i) {
        uint64_t bits;
        std::memcpy(&bits, components + i, sizeof(bits));
        for (size_t j = 0; j < 8; ++j)
            value[200 + i * 8 + j] = uint8_t(bits >> (8 * j));
    }
    return value;
}

static std::vector<uint8_t> colorArchive(std::vector<Entry> entries,
    bool appearanceKeys = false, unsigned malformedAppearance = 0)
{
    auto context = bom_alloc_empty(bom_context_memory(nullptr, 0));
    assert(context);
    std::vector<uint8_t> carHeader(sizeof(car_header));
    std::memcpy(carHeader.data(), "RATC", 4);
    put32(carHeader, 8, 17);
    put32(carHeader, 16, uint32_t(entries.size()));
    bom_variable_add(context, "CARHEADER", int(bom_index_add(context, carHeader.data(), carHeader.size())));

    std::vector<uint8_t> keyFormat(sizeof(car_key_format) + 12);
    std::memcpy(keyFormat.data(), "tmfk", 4);
    put32(keyFormat, 8, 3);
    for (size_t i = 0; i < 3; ++i)
        put32(keyFormat, 12 + i * 4, std::vector<uint32_t>{appearanceKeys ? 7u : 4u, 17, 12}[i]);
    bom_variable_add(context, "KEYFORMAT", int(bom_index_add(context, keyFormat.data(), keyFormat.size())));

    const char name[] = "owned.color";
    std::vector<uint8_t> facet(sizeof(car_facet_value) + 4);
    put16(facet, 4, 1);
    put16(facet, 6, 17);
    put16(facet, 8, 9);
    writeTree(context, "FACETKEYS", {{std::vector<uint8_t>(name, name + sizeof(name) - 1), facet}});
    writeTree(context, "RENDITIONS", std::move(entries));
    if (appearanceKeys) {
        const std::string system = "NSAppearanceNameSystem";
        const std::string dark = "NSAppearanceNameDarkAqua";
        std::vector<uint8_t> systemValue(2), darkValue(2);
        put16(systemValue, 0, 13);
        put16(darkValue, 0, 27);
        if (malformedAppearance == 1)
            darkValue.pop_back();
        if (malformedAppearance == 2)
            put16(darkValue, 0, 13);
        writeTree(context, "APPEARANCEKEYS", {
            {std::vector<uint8_t>(system.begin(), system.end()), systemValue},
            {std::vector<uint8_t>(dark.begin(), dark.end()), darkValue}});
    }
    const auto memory = bom_memory(context);
    const auto first = static_cast<const uint8_t*>(memory->data);
    std::vector<uint8_t> archive(first, first + memory->size);
    bom_free(context);
    return archive;
}

static void colorControls()
{
    CatalogError error;
    NamedColor color = {NamedColorSpace::SRGB, {-1, -2, -3, -4}};
    auto lookup = [&](std::vector<Entry> entries) {
        auto catalog = CheckedCatalog::Open(colorArchive(std::move(entries)), &error);
        assert(catalog);
        return catalog->colorNamed("owned.color", &color, &error);
    };
    assert(lookup({{tuple(0, 9, 1), colorValue()}}));
    assert(error == CatalogError::None && color.colorSpace == NamedColorSpace::SRGB);
    assert(color.components[0] == 0.25 && color.components[1] == 0.5 &&
        color.components[2] == 0.75 && color.components[3] == 0.625);
    assert(lookup({{tuple(5, 9, 1), colorValue()}})); // Sole trait family.
    assert(lookup({{tuple(0, 9, 1), colorValue()}, {tuple(5, 9, 1), colorValue(0.9)}}));
    assert(color.components[0] == 0.25); // Default wins regardless of nondefault value.

    const NamedColor previous = color;
    auto failed = [&](std::vector<Entry> entries, CatalogError expected) {
        assert(!lookup(std::move(entries)) && error == expected);
        assert(std::memcmp(&color, &previous, sizeof(color)) == 0);
    };
    failed({{tuple(4, 9, 1), colorValue()}, {tuple(5, 9, 1), colorValue()}}, CatalogError::AmbiguousVariant);
    failed({{tuple(0, 9, 1), colorValue()}, {tuple(0, 9, 2), colorValue()}}, CatalogError::AmbiguousVariant);
    failed({{tuple(0, 8, 1), colorValue()}}, CatalogError::NotFound);

    for (auto field : std::vector<std::pair<size_t, uint32_t>>{{4, 2}, {8, 1}, {24, 1}, {36, 1000},
             {188, 2}, {192, 3}, {192, 0x101}}) {
        auto value = colorValue();
        put32(value, field.first, field.second);
        failed({{tuple(0, 9, 1), value}}, CatalogError::Unsupported);
    }
    for (auto field : std::vector<std::pair<size_t, uint32_t>>{{12, 1}, {16, 1}, {180, 47},
             {196, 0}, {196, UINT32_MAX}}) {
        auto value = colorValue();
        put32(value, field.first, field.second);
        failed({{tuple(0, 9, 1), value}}, CatalogError::Malformed);
    }
    auto unsupportedDefault = colorValue();
    put32(unsupportedDefault, 192, 3);
    failed({{tuple(0, 9, 1), unsupportedDefault}, {tuple(5, 9, 1), colorValue()}}, CatalogError::Unsupported);

    auto value = colorValue();
    value.pop_back();
    put32(value, 180, 47);
    failed({{tuple(0, 9, 1), value}}, CatalogError::Malformed);
    value = colorValue();
    value[184] = 0;
    failed({{tuple(0, 9, 1), value}}, CatalogError::Malformed);
    for (double invalid : {std::numeric_limits<double>::infinity(), std::numeric_limits<double>::quiet_NaN(), -0.1, 1.1})
        failed({{tuple(0, 9, 1), colorValue(invalid)}}, CatalogError::Malformed);

    auto catalog = CheckedCatalog::Open(colorArchive({{tuple(0, 9, 1), colorValue()}}), &error);
    assert(catalog);
    assert(!catalog->colorNamed("missing", &color, &error) && error == CatalogError::NotFound);
    assert(!catalog->colorNamed("", &color, &error) && error == CatalogError::InvalidArgument);
    assert(!catalog->colorNamed("owned.color", nullptr, &error) && error == CatalogError::InvalidArgument);
    assert(std::memcmp(&color, &previous, sizeof(color)) == 0);
    std::puts("CATALOG COLOR PASS exact components ownership default ambiguity malformed unsupported output");
}



static void colorAppearanceControls()
{
    CatalogError error;
    NamedColor color;
    auto catalog = CheckedCatalog::Open(colorArchive({
        {tuple(13, 9, 1), colorValue(0.2)}, {tuple(27, 9, 1), colorValue(0.8)}}, true), &error);
    assert(catalog);
    assert(catalog->colorNamed("owned.color", NamedColorAppearance::Default, &color, &error));
    assert(color.components[0] == 0.2);
    assert(catalog->colorNamed("owned.color", NamedColorAppearance::DarkAqua, &color, &error));
    assert(color.components[0] == 0.8); // IDs are remapped, not implicitly 0/1.
    const NamedColor previous = color;

    auto badDark = colorValue();
    put32(badDark, 192, 3);
    catalog = CheckedCatalog::Open(colorArchive({
        {tuple(13, 9, 1), colorValue()}, {tuple(27, 9, 1), badDark}}, true), &error);
    assert(catalog);
    assert(!catalog->colorNamed("owned.color", NamedColorAppearance::DarkAqua, &color, &error));
    assert(error == CatalogError::Unsupported && std::memcmp(&color, &previous, sizeof(color)) == 0);

    catalog = CheckedCatalog::Open(colorArchive({
        {tuple(13, 9, 1), colorValue()}, {tuple(27, 9, 1), colorValue()},
        {tuple(27, 9, 2), colorValue()}}, true), &error);
    assert(catalog);
    assert(!catalog->colorNamed("owned.color", NamedColorAppearance::DarkAqua, &color, &error));
    assert(error == CatalogError::AmbiguousVariant && std::memcmp(&color, &previous, sizeof(color)) == 0);
    assert(!catalog->colorNamed("owned.color", static_cast<NamedColorAppearance>(99), &color, &error));
    assert(error == CatalogError::InvalidArgument);

    catalog = CheckedCatalog::Open(colorArchive({{tuple(13, 9, 1), colorValue()}}, true), &error);
    assert(catalog && catalog->colorNamed("owned.color", NamedColorAppearance::DarkAqua, &color, &error));
    assert(color.components[0] == 0.25); // Universal rendition, no dedicated dark color.
    for (unsigned malformed : {1u, 2u}) {
        assert(!CheckedCatalog::Open(colorArchive({{tuple(13, 9, 1), colorValue()}}, true, malformed), &error));
        assert(error == CatalogError::Malformed);
    }
    std::puts("CATALOG COLOR APPEARANCE PASS mapped IDs dark default universal ambiguity malformed failure");
}

static void vendorColorControls(const char* path)
{
    CatalogError error;
    auto catalog = CheckedCatalog::Open(read(path), &error);
    assert(catalog);
    NamedColor color;
    assert(catalog->colorNamed("AvatarView/borderColor", &color, &error));
    assert(color.colorSpace == NamedColorSpace::SRGB);
    for (size_t i = 0; i < 3; ++i)
        assert(color.components[i] == 200.0 / 255.0);
    assert(color.components[3] == 1);
    assert(catalog->colorNamed("AvatarView/borderColor", NamedColorAppearance::DarkAqua, &color, &error));
    for (size_t i = 0; i < 3; ++i)
        assert(color.components[i] == 110.0 / 255.0);
    assert(color.components[3] == 1);
    assert(catalog->colorNamed("FluentColors/cornFlowerShade30", NamedColorAppearance::DarkAqua, &color, &error));
    const double expected[] = {44.0 / 255.0, 60.0 / 255.0, 133.0 / 255.0, 1};
    for (size_t i = 0; i < 4; ++i)
        assert(color.components[i] == expected[i]);
    const NamedColor previous = color;
    assert(!catalog->colorNamed("cornFlowerShade30", &color, &error));
    assert(error == CatalogError::NotFound && std::memcmp(&color, &previous, sizeof(color)) == 0);
    catalog.reset();
    for (size_t i = 0; i < 4; ++i)
        assert(color.components[i] == expected[i]);
    std::puts("VENDOR COLOR PASS AvatarView/borderColor default+dark universal cornFlower exact RGBA ownership");
}

int main(int argc, char** argv)
{
    std::setvbuf(stdout, nullptr, _IONBF, 0);
    assert(argc == 1 || argc == 2 || argc == 7 || argc == 9);
    colorControls();
    colorAppearanceControls();
    familyControls();
    ownedControls(RasterFormat::GA8);
    ownedControls(RasterFormat::BGRA8);
    std::puts("CHECKED CATALOG OWNED PASS default1x2x crop ownership malformed");
    if (argc == 2)
        vendorColorControls(argv[1]);
    else if (argc == 7 || argc == 9)
        vendorControls(argc, argv);
    else
        std::puts("VENDOR COVERAGE NOT SUPPLIED");
    return 0;
}
