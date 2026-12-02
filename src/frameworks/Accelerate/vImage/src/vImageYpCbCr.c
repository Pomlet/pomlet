/*
 This file is part of Darling.

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// Y'CbCr to RGB conversion of 8-bit video formats.

#include <Accelerate/vImage.h>
#include <string.h>

static const vImage_YpCbCrToARGBMatrix ITU_R_601_4 = {1.0f, 1.402f, -0.7141363f, -0.3441363f, 1.772f};
const vImage_YpCbCrToARGBMatrix *kvImage_YpCbCrToARGBMatrix_ITU_R_601_4 = &ITU_R_601_4;

// What vImage_YpCbCrToARGB.opaque holds: the clamp limits and the per-unit gains applied after removing the biases.
typedef struct {
    float Yp, Cr_R, Cr_G, Cb_G, Cb_B;
    float YpBias, CbCrBias;
    float YpMin, YpMax, CbCrMin, CbCrMax;
    vImageYpCbCrType inType;
    vImageARGBType outType;
} PomletYpCbCrConversion;

_Static_assert(sizeof(PomletYpCbCrConversion) <= sizeof(((vImage_YpCbCrToARGB *)0)->opaque), "conversion too large");

vImage_Error vImageConvert_YpCbCrToARGB_GenerateConversion(const vImage_YpCbCrToARGBMatrix *matrix,
                                                           const vImage_YpCbCrPixelRange *pixelRange,
                                                           vImage_YpCbCrToARGB *outInfo,
                                                           vImageYpCbCrType inYpCbCrType,
                                                           vImageARGBType outARGBType,
                                                           vImage_Flags flags) {
    (void)flags;
    if (matrix == NULL || pixelRange == NULL || outInfo == NULL)
        return kvImageNullPointerArgument;
    if (inYpCbCrType != kvImage420Yp8_CbCr8 || outARGBType != kvImageARGB8888)
        return kvImageUnsupportedConversion;
    if (pixelRange->YpRangeMax <= pixelRange->Yp_bias || pixelRange->CbCrRangeMax <= pixelRange->CbCr_bias)
        return kvImageInvalidParameter;

    // Y' = 1.0 encodes as YpRangeMax and CbCr = 0.5 as CbCrRangeMax; the results scale to 0...255.
    float yp = 255.0f / (pixelRange->YpRangeMax - pixelRange->Yp_bias);
    float cbcr = 127.5f / (pixelRange->CbCrRangeMax - pixelRange->CbCr_bias);
    PomletYpCbCrConversion conversion = {
        matrix->Yp * yp, matrix->Cr_R * cbcr, matrix->Cr_G * cbcr, matrix->Cb_G * cbcr, matrix->Cb_B * cbcr,
        pixelRange->Yp_bias, pixelRange->CbCr_bias,
        pixelRange->YpMin, pixelRange->YpMax, pixelRange->CbCrMin, pixelRange->CbCrMax,
        inYpCbCrType, outARGBType,
    };
    memset(outInfo, 0, sizeof(*outInfo));
    memcpy(outInfo->opaque, &conversion, sizeof(conversion));
    return kvImageNoError;
}

static float clampf(float value, float low, float high) {
    return value < low ? low : value > high ? high : value;
}

static uint8_t channel8(float value) {
    value += 0.5f;
    return value <= 0.0f ? 0 : value >= 255.0f ? 255 : (uint8_t)value;
}

static int bufferFits(const vImage_Buffer *buffer, vImagePixelCount width, vImagePixelCount height, size_t bytesPerPixel) {
    return buffer->data != NULL && buffer->width >= width && buffer->height >= height &&
           buffer->rowBytes >= buffer->width * bytesPerPixel;
}

// srcYp has one Y' byte per pixel; srcCbCr has one Cb, Cr byte pair per 2x2 pixel block.
vImage_Error vImageConvert_420Yp8_CbCr8ToARGB8888(const vImage_Buffer *srcYp,
                                                  const vImage_Buffer *srcCbCr,
                                                  const vImage_Buffer *dest,
                                                  const vImage_YpCbCrToARGB *info,
                                                  const uint8_t permuteMap[4],
                                                  const uint8_t alpha,
                                                  vImage_Flags flags) {
    (void)flags;
    if (srcYp == NULL || srcCbCr == NULL || dest == NULL || info == NULL || dest->data == NULL)
        return kvImageNullPointerArgument;

    PomletYpCbCrConversion conversion;
    memcpy(&conversion, info->opaque, sizeof(conversion));
    if (conversion.inType != kvImage420Yp8_CbCr8 || conversion.outType != kvImageARGB8888)
        return kvImageInvalidParameter;

    static const uint8_t identity[4] = {0, 1, 2, 3};
    const uint8_t *order = permuteMap ? permuteMap : identity;
    for (unsigned i = 0; i < 4; ++i)
        if (order[i] > 3)
            return kvImageInvalidParameter;

    vImagePixelCount width = dest->width, height = dest->height;
    if (dest->rowBytes < width * 4)
        return kvImageInvalidRowBytes;
    if (!bufferFits(srcYp, width, height, 1) || !bufferFits(srcCbCr, (width + 1) / 2, (height + 1) / 2, 2))
        return kvImageRoiLargerThanInputBuffer;

    for (vImagePixelCount y = 0; y < height; ++y) {
        const uint8_t *luma = (const uint8_t *)srcYp->data + y * srcYp->rowBytes;
        const uint8_t *chroma = (const uint8_t *)srcCbCr->data + (y / 2) * srcCbCr->rowBytes;
        uint8_t *output = (uint8_t *)dest->data + y * dest->rowBytes;
        for (vImagePixelCount x = 0; x < width; ++x) {
            float yp = (clampf(luma[x], conversion.YpMin, conversion.YpMax) - conversion.YpBias) * conversion.Yp;
            float cb = clampf(chroma[(x / 2) * 2], conversion.CbCrMin, conversion.CbCrMax) - conversion.CbCrBias;
            float cr = clampf(chroma[(x / 2) * 2 + 1], conversion.CbCrMin, conversion.CbCrMax) - conversion.CbCrBias;

            uint8_t argb[4] = {
                alpha,
                channel8(yp + conversion.Cr_R * cr),
                channel8(yp + conversion.Cr_G * cr + conversion.Cb_G * cb),
                channel8(yp + conversion.Cb_B * cb),
            };
            for (unsigned i = 0; i < 4; ++i)
                output[x * 4 + i] = argb[order[i]];
        }
    }
    return kvImageNoError;
}
