#include "LosslessBitmap.h"
#include "lzfse.h"
#include "lzfse_internal.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <utility>

namespace car {
namespace {

const size_t byteLimit = 1024 * 1024;

uint32_t little32(const uint8_t* data)
{
    return uint32_t(data[0]) | uint32_t(data[1]) << 8 |
        uint32_t(data[2]) << 16 | uint32_t(data[3]) << 24;
}

bool fail(LosslessError value, LosslessError* error)
{
    if (error)
        *error = value;

    return false;
}

bool pixelCount(BitmapGeometry geometry, RasterFormat format, size_t* count)
{
    const size_t channels = size_t(format);
    if (!geometry.width || !geometry.height || (channels != 2 && channels != 4))
        return false;

    if (geometry.width > byteLimit / channels ||
        geometry.height > byteLimit / (size_t(geometry.width) * channels))
        return false;

    *count = size_t(geometry.width) * geometry.height * channels;
    return true;
}

// Explicit modulo-16 conversion avoids narrowing an out-of-range signed value.
int32_t signed16(int32_t value)
{
    const uint32_t bits = uint32_t(value) & 0xffff;
    return bits < 0x8000 ? int32_t(bits) : int32_t(bits) - 0x10000;
}

bool reconstruct(const std::vector<uint8_t>& data, BitmapGeometry geometry,
    size_t channels, std::vector<uint8_t>* output)
{
    const size_t pixels = size_t(geometry.width) * geometry.height;
    const size_t residualChannels = channels - 1;
    const size_t planeBytes = pixels * residualChannels;
    const size_t needed = pixels + geometry.height + 2 * planeBytes;
    if (data.size() != ((needed + 15) & ~size_t(15)))
        return false;

    for (size_t i = needed; i < data.size(); ++i) {
        if (data[i] != 0)
            return false;
    }

    const uint8_t* predictors = data.data() + pixels;
    const uint8_t* high = predictors + geometry.height;
    const uint8_t* low = high + planeBytes;
    std::vector<int32_t> previous(size_t(geometry.width) * residualChannels, 0);
    std::vector<int32_t> current(previous.size(), 0);
    output->resize(pixels * channels);
    for (size_t y = 0; y < geometry.height; ++y) {
        const uint8_t predictor = predictors[y];
        if (predictor > 4)
            return false;

        std::fill(current.begin(), current.end(), 0);
        for (size_t x = 0; x < geometry.width; ++x) {
            for (size_t c = 0; c < residualChannels; ++c) {
                const size_t index = (y * geometry.width + x) * residualChannels + c;
                const uint32_t code = uint32_t(high[index]) * 256 + low[index];
                current[x * residualChannels + c] = code & 1 ? -int32_t(code / 2) : int32_t(code / 2);
            }
        }

        if (predictor == 1 || predictor == 4) {
            for (size_t c = 0; c < residualChannels; ++c)
                current[c] = signed16(current[c] + previous[c]);
        }

        if (predictor == 1) {
            for (size_t i = residualChannels; i < current.size(); i += residualChannels) {
                const bool fromAbove = std::abs(previous[i] - previous[i - residualChannels]) >
                    std::abs(current[i - residualChannels] - previous[i - residualChannels]);
                for (size_t c = 0; c < residualChannels; ++c)
                    current[i + c] = signed16(current[i + c] +
                        (fromAbove ? previous[i + c] : current[i - residualChannels + c]));
            }
        } else if (predictor == 2) {
            for (size_t i = residualChannels; i < current.size(); ++i)
                current[i] = signed16(current[i] + current[i - residualChannels]);
        } else if (predictor == 3) {
            for (size_t i = 0; i < current.size(); ++i)
                current[i] = signed16(current[i] + previous[i]);
        } else if (predictor == 4) {
            for (size_t i = residualChannels; i < current.size(); ++i) {
                int32_t sum = current[i - residualChannels] + previous[i] + 1;
                // Native transform uses a negative-sum adjustment before floor division.
                if (sum < 0)
                    ++sum;

                const int32_t average = sum >= 0 ? sum / 2 : -((-sum + 1) / 2);
                current[i] = signed16(current[i] + average);
            }
        }

        for (size_t x = 0; x < geometry.width; ++x) {
            const size_t source = x * residualChannels;
            const size_t pixel = y * geometry.width + x;
            const size_t dest = pixel * channels;
            if (channels == 2) {
                (*output)[dest] = uint8_t(current[source]);
            } else {
                const int32_t co = signed16(current[source + 1] * 2);
                const int32_t cg = signed16(current[source + 2] * 2);
                const int32_t temporary = signed16(current[source] - cg / 2);
                const int32_t green = signed16(temporary + cg);
                const int32_t red = signed16(temporary - co / 2);
                const int32_t blue = signed16(red + co);
                // Normalize to the existing BGRA contract; public provider bytes are RGBA.
                (*output)[dest] = uint8_t(blue);
                (*output)[dest + 1] = uint8_t(green);
                (*output)[dest + 2] = uint8_t(red);
            }

            (*output)[dest + channels - 1] = data[pixel];
        }

        previous.swap(current);
    }

    return true;
}

}

static bool decodeDmp2(const uint8_t* bytes, size_t byteCount,
    BitmapGeometry geometry, RasterFormat format,
    DecodedBitmap* output, LosslessError* error, bool acceptVariants)
{
    if (!bytes || !output)
        return fail(LosslessError::InvalidArgument, error);

    if (byteCount > byteLimit)
        return fail(LosslessError::LimitExceeded, error);

    if (byteCount < 36)
        return fail(LosslessError::Truncated, error);

    const size_t channels = size_t(format);
    if (channels != 2 && channels != 4)
        return fail(LosslessError::Unsupported, error);

    if (!geometry.width || !geometry.height)
        return fail(LosslessError::InvalidArgument, error);

    size_t expected = 0;
    if (!pixelCount(geometry, format, &expected))
        return fail(LosslessError::LimitExceeded, error);

    if (little32(bytes) != 1 || little32(bytes + 4) != channels ||
        little32(bytes + 12) != 0)
        return fail(LosslessError::Unsupported, error);

    if (little32(bytes + 8) != byteCount - 16 ||
        std::memcmp(bytes + 16, "dmp2", 4))
        return fail(LosslessError::Malformed, error);

    const uint8_t method = bytes[20];
    if ((method != 3 && (!acceptVariants || (method != 2 && method != 4))) || bytes[21] != 1 || bytes[22] != 10 ||
        bytes[23] != channels)
        return fail(LosslessError::Unsupported, error);

    const uint32_t width = uint32_t(bytes[24]) | uint32_t(bytes[25]) << 8;
    const uint32_t height = uint32_t(bytes[26]) | uint32_t(bytes[27]) << 8;
    if (width != geometry.width || height != geometry.height)
        return fail(LosslessError::Malformed, error);

    const uint8_t* stream = bytes + 32;
    const size_t streamSize = byteCount - 32;
    const uint8_t* compressed = stream;
    size_t compressedSize = streamSize;
    size_t expandedBytes = expected;
    size_t paletteCount = 0;
    if (method == 4) {
        // BGRA entries precede a byte-length-prefixed LZFSE stream of 8-bit indices.
        paletteCount = uint32_t(bytes[28]) | uint32_t(bytes[29]) << 8;
        if (format != RasterFormat::BGRA8 || bytes[30] != channels || bytes[31] != 0)
            return fail(LosslessError::Unsupported, error);

        if (!paletteCount || paletteCount > 256)
            return fail(LosslessError::Malformed, error);

        const size_t paletteBytes = paletteCount * channels;
        if (streamSize < paletteBytes + 4)
            return fail(LosslessError::Truncated, error);

        compressed = stream + paletteBytes + 4;
        compressedSize = streamSize - paletteBytes - 4;
        if (little32(stream + paletteBytes) != compressedSize)
            return fail(LosslessError::Malformed, error);

        expandedBytes = expected / channels;
        if (expandedBytes > byteLimit - expected)
            return fail(LosslessError::LimitExceeded, error);
    } else if (little32(bytes + 28) != streamSize) {
        return fail(LosslessError::Malformed, error);
    }

    if (method == 2) {
        const size_t pixels = expected / channels;
        const size_t perPixel = 1 + 2 * (channels - 1);
        if (pixels > (byteLimit - geometry.height - 15) / perPixel)
            return fail(LosslessError::LimitExceeded, error);

        expandedBytes = (pixels * perPixel + geometry.height + 15) & ~size_t(15);
        const size_t rowWorkspace = size_t(geometry.width) * (channels - 1) *
            2 * sizeof(int32_t);
        if (rowWorkspace > byteLimit - expandedBytes)
            return fail(LosslessError::LimitExceeded, error);
    }

    std::vector<uint8_t> expanded(expandedBytes + 1);
    lzfse_decoder_state state = {};
    if (lzfse_decode_buffer(expanded.data(), expandedBytes + 1,
            compressed, compressedSize, &state) != expandedBytes || !state.end_of_stream ||
        state.src != state.src_end || state.dst != expanded.data() + expandedBytes)
        return fail(LosslessError::DecodeFailed, error);

    DecodedBitmap decoded = {geometry, format, {}};
    expanded.resize(expandedBytes);
    if (method == 3) {
        decoded.pixels = std::move(expanded);
    } else if (method == 4) {
        decoded.pixels.resize(expected);
        for (size_t pixel = 0; pixel < expandedBytes; ++pixel) {
            const size_t index = expanded[pixel];
            if (index >= paletteCount)
                return fail(LosslessError::Malformed, error);

            std::memcpy(decoded.pixels.data() + pixel * channels,
                stream + index * channels, channels);
        }
    } else {
        if (!reconstruct(expanded, geometry, channels, &decoded.pixels))
            return fail(LosslessError::Malformed, error);
    }

    *output = std::move(decoded);
    if (error)
        *error = LosslessError::None;

    return true;
}

bool DecodeLosslessDmp2(const uint8_t* bytes, size_t byteCount,
    BitmapGeometry geometry, RasterFormat format,
    DecodedBitmap* output, LosslessError* error)
{
    return decodeDmp2(bytes, byteCount, geometry, format, output, error, false);
}

bool DecodeDmp2(const uint8_t* bytes, size_t byteCount,
    BitmapGeometry geometry, RasterFormat format,
    DecodedBitmap* output, LosslessError* error)
{
    return decodeDmp2(bytes, byteCount, geometry, format, output, error, true);
}

bool CropBottomOrigin(const DecodedBitmap& atlas, BottomOriginRect rect,
    DecodedBitmap* output, LosslessError* error)
{
    if (!output || !rect.width || !rect.height)
        return fail(LosslessError::InvalidArgument, error);

    size_t atlasBytes = 0;
    if (!pixelCount(atlas.geometry, atlas.format, &atlasBytes) ||
        atlas.pixels.size() != atlasBytes)
        return fail(LosslessError::Malformed, error);

    if (rect.x > atlas.geometry.width || rect.width > atlas.geometry.width - rect.x ||
        rect.y > atlas.geometry.height || rect.height > atlas.geometry.height - rect.y)
        return fail(LosslessError::InvalidArgument, error);

    const size_t channels = size_t(atlas.format);
    const size_t rowBytes = size_t(rect.width) * channels;
    const size_t firstRow = atlas.geometry.height - rect.y - rect.height;
    DecodedBitmap crop = {{rect.width, rect.height}, atlas.format,
        std::vector<uint8_t>(rowBytes * rect.height)};
    for (size_t row = 0; row < rect.height; ++row) {
        const size_t sourceOffset = ((firstRow + row) * atlas.geometry.width + rect.x) * channels;
        std::memcpy(crop.pixels.data() + row * rowBytes,
            atlas.pixels.data() + sourceOffset, rowBytes);
    }

    *output = std::move(crop);
    if (error)
        *error = LosslessError::None;

    return true;
}

}
