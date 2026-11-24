#include "LosslessBitmap.h"
#include "lzfse.h"

#include <cassert>
#include <cstdio>
#include <cstring>

using namespace car;

static void put32(std::vector<uint8_t>& bytes, size_t offset, uint32_t value)
{
    for (unsigned i = 0; i < 4; ++i)
        bytes[offset + i] = uint8_t(value >> (i * 8));
}

static std::vector<uint8_t> encode(const std::vector<uint8_t>& indices,
    const std::vector<uint8_t>& palette, BitmapGeometry geometry)
{
    const size_t streamOffset = 36 + palette.size();
    std::vector<uint8_t> bytes(streamOffset + indices.size() * 2 + 4096);
    put32(bytes, 0, 1);
    put32(bytes, 4, 4);
    std::memcpy(bytes.data() + 16, "dmp2", 4);
    bytes[20] = 4;
    bytes[21] = 1;
    bytes[22] = 10;
    bytes[23] = 4;
    bytes[24] = uint8_t(geometry.width);
    bytes[25] = uint8_t(geometry.width >> 8);
    bytes[26] = uint8_t(geometry.height);
    bytes[27] = uint8_t(geometry.height >> 8);
    put32(bytes, 28, uint32_t(palette.size() / 4) | (4u << 16));
    std::memcpy(bytes.data() + 32, palette.data(), palette.size());
    const size_t compressed = lzfse_encode_buffer(bytes.data() + streamOffset,
        bytes.size() - streamOffset, indices.data(), indices.size(), nullptr);
    assert(compressed);
    bytes.resize(streamOffset + compressed);
    put32(bytes, 8, uint32_t(bytes.size() - 16));
    put32(bytes, streamOffset - 4, uint32_t(compressed));

    return bytes;
}

static void rejected(const std::vector<uint8_t>& bytes, BitmapGeometry geometry)
{
    DecodedBitmap output = {{1, 1}, RasterFormat::GA8, {93, 42}};
    LosslessError error;
    assert(!DecodeDmp2(bytes.data(), bytes.size(), geometry,
        RasterFormat::BGRA8, &output, &error));
    assert(output.pixels == std::vector<uint8_t>({93, 42}));
    assert(output.geometry.width == 1 && output.format == RasterFormat::GA8);
}

int main()
{
    const BitmapGeometry geometry = {3, 2};
    const std::vector<uint8_t> palette = {0, 0, 0, 0, 20, 40, 80, 255, 6, 9, 12, 32};
    const std::vector<uint8_t> indices = {0, 1, 2, 2, 0, 1};
    auto bytes = encode(indices, palette, geometry);
    const auto good = bytes;
    const std::vector<uint8_t> expected = {0, 0, 0, 0, 20, 40, 80, 255, 6, 9, 12, 32,
                                         6, 9, 12, 32, 0, 0, 0, 0, 20, 40, 80, 255};
    DecodedBitmap output;
    LosslessError error;
    assert(DecodeDmp2(bytes.data(), bytes.size(), geometry, RasterFormat::BGRA8, &output, &error));
    assert(error == LosslessError::None && output.pixels == expected);
    bytes.clear();
    assert(output.pixels == expected);
    assert(!DecodeLosslessDmp2(good.data(), good.size(), geometry, RasterFormat::BGRA8, &output, &error));
    assert(error == LosslessError::Unsupported && output.pixels == expected);

    for (size_t length = 0; length < good.size(); ++length)
        rejected({good.begin(), good.begin() + length}, geometry);

    for (size_t offset : {size_t(0), 4ul, 8ul, 12ul, 16ul, 20ul, 21ul, 22ul,
                          23ul, 24ul, 26ul, 28ul, 30ul, 31ul, 44ul, good.size() - 1}) {
        bytes = good;
        bytes[offset] ^= 1;
        rejected(bytes, geometry);
    }

    bytes = good;
    put32(bytes, 28, 4u << 16); // Empty palette.
    rejected(bytes, geometry);
    put32(bytes, 28, 257u | (4u << 16));
    rejected(bytes, geometry);
    rejected(encode({0, 1, 3, 2, 0, 1}, palette, geometry), geometry);
    rejected(encode({0, 1, 2, 2, 0}, palette, geometry), geometry);
    rejected(encode({0, 1, 2, 2, 0, 1, 0}, palette, geometry), geometry);

    bytes = good;
    bytes.push_back(0);
    put32(bytes, 8, uint32_t(bytes.size() - 16));
    put32(bytes, 44, uint32_t(bytes.size() - 48));
    rejected(bytes, geometry);
    bytes = good;
    bytes.insert(bytes.end(), good.begin() + 48, good.end());
    put32(bytes, 8, uint32_t(bytes.size() - 16));
    put32(bytes, 44, uint32_t(bytes.size() - 48));
    rejected(bytes, geometry);

    std::vector<uint8_t> fullPalette(256 * 4);
    for (size_t i = 0; i < fullPalette.size(); ++i)
        fullPalette[i] = uint8_t(i);
    bytes = encode({255}, fullPalette, {1, 1});
    assert(DecodeDmp2(bytes.data(), bytes.size(), {1, 1}, RasterFormat::BGRA8, &output, &error));
    assert(output.pixels == std::vector<uint8_t>({252, 253, 254, 255}));

    std::puts("PALETTED DMP2 PASS pixels ownership bounds truncation invalid-index stream-length");
}
