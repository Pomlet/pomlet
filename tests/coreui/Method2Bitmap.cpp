#include "LosslessBitmap.h"
#include "lzfse.h"

#include <algorithm>
#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <vector>

using namespace car;

static void putLittle32(std::vector<uint8_t> &bytes, size_t offset, uint32_t value)
{
    for (int channel = 0; channel < 4; ++channel)
        bytes[offset + channel] = uint8_t(value >> (8 * channel));
}

static std::vector<uint8_t> readBytes(const char *path)
{
    std::ifstream file(path, std::ios::binary);
    assert(file);

    return {std::istreambuf_iterator<char>(file), {}};
}

static std::vector<uint8_t> wrapPredictors(const std::vector<uint8_t> &predictorBytes,
                                 BitmapGeometry geometry, RasterFormat format)
{
    std::vector<uint8_t> encoded(32 + predictorBytes.size() * 2 + 4096);
    putLittle32(encoded, 0, 1);
    putLittle32(encoded, 4, uint32_t(format));
    std::copy_n("dmp2", 4, encoded.begin() + 16);
    encoded[20] = 2;
    encoded[21] = 1;
    encoded[22] = 10;
    encoded[23] = uint8_t(format);
    encoded[24] = geometry.width;
    encoded[25] = geometry.width >> 8;
    encoded[26] = geometry.height;
    encoded[27] = geometry.height >> 8;

    const size_t compressedSize =
        lzfse_encode_buffer(encoded.data() + 32, encoded.size() - 32, predictorBytes.data(),
                            predictorBytes.size(), nullptr);
    assert(compressedSize);

    encoded.resize(32 + compressedSize);
    putLittle32(encoded, 8, encoded.size() - 16);
    putLittle32(encoded, 28, compressedSize);

    return encoded;
}

static void requireRejected(const std::vector<uint8_t> &encoded, BitmapGeometry geometry,
                   RasterFormat format)
{
    DecodedBitmap output = {{1, 1}, RasterFormat::GA8, {93, 42}};
    LosslessError error;
    assert(!DecodeDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
    assert(output.pixels == std::vector<uint8_t>({93, 42}) && output.geometry.width == 1);
}

static void generatedControls(RasterFormat format)
{
    const BitmapGeometry geometry = {3, 5};
    const size_t channels = size_t(format);
    const size_t pixelCount = 15;
    const size_t residualChannels = channels - 1;
    const size_t expandedSize = pixelCount + 5 + 2 * pixelCount * residualChannels;
    std::vector<uint8_t> predictorBytes((expandedSize + 15) & ~size_t(15), 0);
    std::vector<uint8_t> expectedPixels(pixelCount * channels);

    const int reconstructedRows[5][9] = {{10, -2, 3, 20, 2, -3, 30, 4, 1},
                                   {15, 3, -2, 25, -4, 2, 35, 1, -1},
                                   {20, -3, 4, 30, 2, -2, 40, -1, 3},
                                   {25, 2, -3, 35, -2, 4, 45, 3, -1},
                                   {30, -1, 2, 40, 3, -4, 50, -2, 1}};

    for (size_t y = 0; y < 5; ++y) {
        predictorBytes[pixelCount + y] = y;

        for (size_t x = 0; x < 3; ++x) {
            const size_t pixel = y * 3 + x;
            predictorBytes[pixel] = uint8_t(pixel * 17);

            for (size_t component = 0; component < residualChannels; ++component) {
                const int value = reconstructedRows[y][x * 3 + component];
                int prediction = 0;

                if (y == 1) {
                    if (!x)
                        prediction = reconstructedRows[y - 1][component];
                    else {
                        const int left = reconstructedRows[y][(x - 1) * 3];
                        const int above = reconstructedRows[y - 1][x * 3];
                        const int aboveLeft = reconstructedRows[y - 1][(x - 1) * 3];

                        prediction = std::abs(above - aboveLeft) > std::abs(left - aboveLeft)
                                         ? reconstructedRows[y - 1][x * 3 + component]
                                         : reconstructedRows[y][(x - 1) * 3 + component];
                    }
                }
                if (y == 2 && x)
                    prediction = reconstructedRows[y][(x - 1) * 3 + component];
                if (y == 3)
                    prediction = reconstructedRows[y - 1][x * 3 + component];
                if (y == 4)
                    prediction = !x ? reconstructedRows[y - 1][component]
                                    : (reconstructedRows[y][(x - 1) * 3 + component] +
                                       reconstructedRows[y - 1][x * 3 + component] + 1) /
                                          2;

                const int residual = value - prediction;
                const uint16_t code = uint16_t(std::abs(residual) * 2 + (residual < 0));
                const size_t index = pixel * residualChannels + component;
                predictorBytes[pixelCount + 5 + index] = code >> 8;
                predictorBytes[pixelCount + 5 + pixelCount * residualChannels + index] = code;
            }

            if (channels == 2)
                expectedPixels[pixel * channels] = reconstructedRows[y][x * 3];
            else {
                const int luma = reconstructedRows[y][x * 3];
                const int chromaOrange = reconstructedRows[y][x * 3 + 1];
                const int chromaGreen = reconstructedRows[y][x * 3 + 2];

                expectedPixels[pixel * 4] = uint8_t(luma - chromaGreen + chromaOrange);
                expectedPixels[pixel * 4 + 1] = uint8_t(luma + chromaGreen);
                expectedPixels[pixel * 4 + 2] = uint8_t(luma - chromaGreen - chromaOrange);
            }

            expectedPixels[pixel * channels + channels - 1] = predictorBytes[pixel];
        }
    }

    auto encoded = wrapPredictors(predictorBytes, geometry, format);
    DecodedBitmap output;
    LosslessError error;
    assert(DecodeDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
    assert(output.pixels == expectedPixels);

    const auto ownedPixels = output.pixels;
    std::fill(encoded.begin(), encoded.end(), 0);
    assert(output.pixels == ownedPixels);

    encoded = wrapPredictors(predictorBytes, geometry, format);
    for (size_t length = 0; length < encoded.size(); ++length) {
        auto truncated = encoded;
        truncated.resize(length);
        requireRejected(truncated, geometry, format);
    }

    for (size_t index : {size_t(0), size_t(4), size_t(8), size_t(12), size_t(16), size_t(20),
                         size_t(21), size_t(22), size_t(23), size_t(24), size_t(26), size_t(28)}) {
        auto mutated = encoded;
        mutated[index] ^= 0x80;
        requireRejected(mutated, geometry, format);
    }

    predictorBytes[pixelCount] = 5;
    requireRejected(wrapPredictors(predictorBytes, geometry, format), geometry, format);
    predictorBytes[pixelCount] = 0;
    if (predictorBytes.size() > expandedSize) {
        predictorBytes.back() = 1;
        requireRejected(wrapPredictors(predictorBytes, geometry, format), geometry, format);
        predictorBytes.back() = 0;
        predictorBytes.push_back(0);
        requireRejected(wrapPredictors(predictorBytes, geometry, format), geometry, format);
    }

    assert(!DecodeLosslessDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error));
    requireRejected(encoded, {UINT32_MAX, UINT32_MAX}, format);

    puts(channels == 2 ? "METHOD2 GA generated predictors/ownership/mutations PASS"
                       : "METHOD2 color generated predictors/ownership/mutations PASS");
}

static void arithmeticEdges()
{
    for (const auto &row : std::vector<std::vector<int>>{{32767, 32767, 2}, {-3, -4, 0, 0}}) {
        const bool wrapEdge = row.size() == 3;
        BitmapGeometry geometry = wrapEdge ? BitmapGeometry{1, 3} : BitmapGeometry{2, 2};
        const size_t pixelCount = row.size();
        const size_t expandedSize = 3 * pixelCount + geometry.height;
        std::vector<uint8_t> predictorBytes((expandedSize + 15) & ~size_t(15), 0);
        for (size_t i = 0; i < pixelCount; ++i) {
            predictorBytes[i] = 255;
            const uint16_t code = uint16_t(std::abs(row[i]) * 2 + (row[i] < 0));
            predictorBytes[pixelCount + geometry.height + i] = code >> 8;
            predictorBytes[2 * pixelCount + geometry.height + i] = code;
        }

        if (wrapEdge) {
            predictorBytes[pixelCount] = 0;
            predictorBytes[pixelCount + 1] = predictorBytes[pixelCount + 2] = 3;
        } else {
            predictorBytes[pixelCount] = 0;
            predictorBytes[pixelCount + 1] = 4;
        }

        auto encoded = wrapPredictors(predictorBytes, geometry, RasterFormat::GA8);
        DecodedBitmap output;
        LosslessError error;
        assert(DecodeDmp2(encoded.data(), encoded.size(), geometry, RasterFormat::GA8, &output,
                          &error));
        const std::vector<uint8_t> expected =
            wrapEdge ? std::vector<uint8_t>{255, 255, 254, 255, 0, 255}
                     : std::vector<uint8_t>{253, 255, 252, 255, 253, 255, 253, 255};
        assert(output.pixels == expected);
    }

    puts("METHOD2 modulo16 and negative predictor4 average PASS");
}

static void workspaceBounds()
{
    for (RasterFormat format : {RasterFormat::GA8, RasterFormat::BGRA8}) {
        const BitmapGeometry geometry = {65535, 1};
        const size_t channels = size_t(format);
        const size_t needed = geometry.width * (1 + 2 * (channels - 1)) + 1;
        std::vector<uint8_t> raw((needed + 15) & ~size_t(15), 0);
        auto encoded = wrapPredictors(raw, geometry, format);
        DecodedBitmap output;
        LosslessError error;
        const bool decoded =
            DecodeDmp2(encoded.data(), encoded.size(), geometry, format, &output, &error);
        if (format == RasterFormat::GA8) {
            assert(decoded && output.pixels.size() == geometry.width * channels);
        } else {
            assert(!decoded && error == LosslessError::LimitExceeded);
        }
    }

    puts("METHOD2 explicit total workspace wide-format bound PASS");
}

static void nativeCrop(const char *atlasPath, const char *referencePath, BitmapGeometry geometry,
                       RasterFormat format, BottomOriginRect rectangle)
{
    const auto archive = readBytes(atlasPath);
    assert(archive.size() >= 184);
    const size_t infoSize = uint32_t(archive[168]) + uint32_t(archive[169]) * 256 +
                            uint32_t(archive[170]) * 65536 + uint32_t(archive[171]) * 16777216;
    const size_t payloadOffset = 184 + infoSize + 16;
    assert(payloadOffset < archive.size());

    DecodedBitmap atlas;
    DecodedBitmap crop;
    LosslessError error;
    assert(DecodeDmp2(archive.data() + payloadOffset, archive.size() - payloadOffset, geometry,
                      format, &atlas, &error));
    assert(CropBottomOrigin(atlas, rectangle, &crop, &error));

    if (format == RasterFormat::BGRA8) {
        // Shared method3 contract: native public provider bytes use RGBA order.
        for (size_t offset = 0; offset < crop.pixels.size(); offset += 4)
            std::swap(crop.pixels[offset], crop.pixels[offset + 2]);
    }

    assert(crop.pixels == readBytes(referencePath));
}

int main(int argc, char **argv)
{
    assert(argc == 1 || argc == 3 || argc == 5);

    arithmeticEdges();
    workspaceBounds();
    generatedControls(RasterFormat::GA8);
    generatedControls(RasterFormat::BGRA8);

    if (argc == 1)
        return 0;

    nativeCrop(argv[1], argv[2], {230, 192}, RasterFormat::BGRA8, {116, 154, 36, 36});
    puts("METHOD2 unchanged native all5184 crop bytes PASS");

    if (argc == 5) {
        nativeCrop(argv[3], argv[4], {138, 104}, RasterFormat::GA8, {104, 36, 32, 32});
        puts("METHOD2 unchanged native GA all2048 source bytes PASS");
    }
}
