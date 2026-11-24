#include "LosslessBitmap.h"
#include "lzfse.h"

#include <cassert>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>

using namespace car;

static void put32(std::vector<uint8_t>& data, size_t offset, uint32_t value)
{
    for (unsigned i = 0; i < 4; ++i)
        data[offset + i] = uint8_t(value >> (i * 8));
}

static std::vector<uint8_t> read(const char* path)
{
    std::ifstream stream(path, std::ios::binary);
    assert(stream.good());

    return std::vector<uint8_t>(std::istreambuf_iterator<char>(stream), {});
}

static std::vector<uint8_t> wrap(const std::vector<uint8_t>& pixels,
    BitmapGeometry geometry, RasterFormat format)
{
    std::vector<uint8_t> data(pixels.size() * 2 + 256);
    size_t size = lzfse_encode_buffer(data.data() + 32, data.size() - 32,
        pixels.data(), pixels.size(), nullptr);
    assert(size);
    data.resize(size + 32);
    put32(data, 0, 1);
    put32(data, 4, uint32_t(format));
    put32(data, 8, uint32_t(size + 16));
    put32(data, 12, 0);
    std::memcpy(data.data() + 16, "dmp2", 4);
    data[20] = 3;
    data[21] = 1;
    data[22] = 10;
    data[23] = uint8_t(format);
    data[24] = uint8_t(geometry.width);
    data[25] = uint8_t(geometry.width >> 8);
    data[26] = uint8_t(geometry.height);
    data[27] = uint8_t(geometry.height >> 8);
    put32(data, 28, uint32_t(size));

    return data;
}

static void synthetic(RasterFormat format)
{
    BitmapGeometry geometry = {156, 78};
    const size_t channels = size_t(format);
    std::vector<uint8_t> pixels(geometry.width * geometry.height * channels);
    for (size_t y = 0; y < geometry.height; ++y) {
        for (size_t x = 0; x < geometry.width; ++x) {
            for (size_t c = 0; c < channels; ++c)
                pixels[(y * geometry.width + x) * channels + c] = uint8_t(x * (c + 1) + y * 3);
        }
    }

    std::vector<uint8_t> encoded = wrap(pixels, geometry, format);
    DecodedBitmap output;
    LosslessError error = LosslessError::None;
    assert(DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
    assert(error == LosslessError::None && output.pixels == pixels);
    encoded.clear(); // output must survive source destruction

    DecodedBitmap crop;
    assert(CropBottomOrigin(output, {11, 7, 19, 13}, &crop, &error));
    for (size_t row = 0; row < 13; ++row) {
        size_t offset = ((78 - 7 - 13 + row) * 156 + 11) * channels;
        assert(!std::memcmp(crop.pixels.data() + row * 19 * channels,
            pixels.data() + offset, 19 * channels));
    }

    const std::vector<uint8_t> retained = crop.pixels;
    assert(!CropBottomOrigin(output, {UINT32_MAX, 0, 1, 1}, &crop, &error));
    assert(crop.pixels == retained);
    assert(!CropBottomOrigin(output, {0, UINT32_MAX, 1, 1}, &crop, &error));
    assert(!CropBottomOrigin(output, {0, 0, 0, 1}, &crop, &error));
    assert(!CropBottomOrigin(output, {0, 0, 157, 1}, &crop, &error));

    encoded = wrap(pixels, geometry, format);
    const std::vector<uint8_t> unchanged = output.pixels;
    for (size_t length = 0; length < encoded.size(); ++length) {
        assert(!DecodeLosslessDmp2(encoded.data(), length, geometry, format, &output, &error));
        assert(output.pixels == unchanged);
    }

    for (size_t offset : {size_t(0), 4ul, 8ul, 12ul, 16ul, 20ul, 21ul, 22ul, 23ul, 24ul, 26ul, 28ul, 32ul, encoded.size() - 1}) {
        encoded[offset] ^= 1;
        assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
        assert(output.pixels == unchanged);
        encoded[offset] ^= 1;
    }
    const std::vector<uint8_t> good = encoded;
    encoded.push_back(0);
    put32(encoded, 8, uint32_t(encoded.size() - 16));
    put32(encoded, 28, uint32_t(encoded.size() - 32));
    assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
    encoded = good;
    encoded.insert(encoded.end(), good.begin() + 32, good.end());
    put32(encoded, 8, uint32_t(encoded.size() - 16));
    put32(encoded, 28, uint32_t(encoded.size() - 32));
    assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
    encoded = good;

    assert(!DecodeLosslessDmp2(nullptr, 0, geometry, format, &output, &error));
    assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), {0, 78}, format, &output, &error));
    assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), {UINT32_MAX, UINT32_MAX}, format, &output, &error));
    assert(error == LosslessError::LimitExceeded);
    assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry, RasterFormat(3), &output, &error));
    assert(error == LosslessError::Unsupported);
}

static void native(const char* atlasPath, const char* referencePath,
    BitmapGeometry geometry, RasterFormat format, BottomOriginRect rectangle)
{
    const std::vector<uint8_t> archive = read(atlasPath);
    assert(archive.size() >= 184);
    uint32_t info = uint32_t(archive[168]) | uint32_t(archive[169]) << 8 |
        uint32_t(archive[170]) << 16 | uint32_t(archive[171]) << 24;
    size_t offset = 184 + info + 16;
    assert(offset < archive.size());

    DecodedBitmap atlas;
    DecodedBitmap crop;
    LosslessError error;
    assert(DecodeLosslessDmp2(archive.data() + offset, archive.size() - offset,
        geometry, format, &atlas, &error));
    assert(CropBottomOrigin(atlas, rectangle, &crop, &error));
    if (format == RasterFormat::BGRA8) {
        for (size_t p = 0; p < crop.pixels.size(); p += 4)
            std::swap(crop.pixels[p], crop.pixels[p + 2]);
    }

    assert(crop.pixels == read(referencePath));
}

int main(int argc, char** argv)
{
    assert(argc == 1 || argc == 5);

    // Small raw and medium LZVN blocks are legal single LZFSE streams too.
    for (size_t size : {size_t(8), size_t(2048)}) {
        BitmapGeometry geometry = {uint32_t(size / 2), 1};
        std::vector<uint8_t> pixels(size, 19);
        std::vector<uint8_t> encoded = wrap(pixels, geometry, RasterFormat::GA8);
        DecodedBitmap decoded;
        LosslessError error;
        assert(DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry,
            RasterFormat::GA8, &decoded, &error));
        assert(decoded.pixels == pixels);
    }

    std::vector<uint8_t> transparent(40 * 40 * 2, 0);
    std::vector<uint8_t> encoded = wrap(transparent, {40, 40}, RasterFormat::GA8);
    DecodedBitmap blank;
    LosslessError error;
    assert(DecodeLosslessDmp2(encoded.data(), encoded.size(), {40, 40},
        RasterFormat::GA8, &blank, &error));
    assert(blank.pixels == transparent);

    synthetic(RasterFormat::GA8);
    synthetic(RasterFormat::BGRA8);
    if (argc == 5) {
        native(argv[1], argv[2], {162, 142}, RasterFormat::BGRA8, {22, 122, 18, 18});
        native(argv[3], argv[4], {82, 78}, RasterFormat::GA8, {2, 60, 16, 16});
    }

    std::printf("LOSSLESS DMP2 PASS synthetic2 truncation mutations bounds ownership native=%s\n",
        argc == 5 ? "1808-bytes-matched" : "not-supplied");
    return 0;
}
