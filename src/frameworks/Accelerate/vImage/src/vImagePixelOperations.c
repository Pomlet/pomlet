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


// Pixel operations on 8-bit ARGB buffers and planes.

#include <Accelerate/vImage.h>
#include <float.h>
#include <stdint.h>
#include <string.h>

static vImage_Error PomletValidateBuffer(const vImage_Buffer *buffer, size_t bytesPerPixel, int requireData) {
    if (buffer == NULL || (requireData && buffer->data == NULL))
        return kvImageNullPointerArgument;
    if (buffer->width > SIZE_MAX / bytesPerPixel)
        return kvImageInvalidParameter;
    size_t pixelBytes = buffer->width * bytesPerPixel;
    if (buffer->rowBytes < pixelBytes)
        return kvImageInvalidRowBytes;
    if (buffer->height != 0 && buffer->rowBytes != 0 &&
        buffer->height - 1 > (SIZE_MAX - pixelBytes) / buffer->rowBytes)
        return kvImageInvalidParameter;
    if (buffer->height != 0 && pixelBytes != 0) {
        size_t extent = (buffer->height - 1) * buffer->rowBytes + pixelBytes;
        if (requireData && (uintptr_t)buffer->data > UINTPTR_MAX - extent)
            return kvImageInvalidParameter;
    }
    return kvImageNoError;
}

static int Pomlet8888BuffersOverlap(const vImage_Buffer *src, const vImage_Buffer *dest) {
    if (src->width == 0 || src->height == 0 || dest->width == 0 || dest->height == 0)
        return 0;
    uintptr_t source = (uintptr_t)src->data;
    uintptr_t destination = (uintptr_t)dest->data;
    size_t sourceBytes = (src->height - 1) * src->rowBytes + src->width * 4;
    size_t destinationBytes = (dest->height - 1) * dest->rowBytes + dest->width * 4;
    return source < destination + destinationBytes && destination < source + sourceBytes;
}

vImage_Error vImageDilate_ARGBFFFF(const vImage_Buffer *src,
                                   const vImage_Buffer *dest,
                                   vImagePixelCount srcOffsetToROI_X,
                                   vImagePixelCount srcOffsetToROI_Y,
                                   const float *kernel,
                                   vImagePixelCount kernel_height,
                                   vImagePixelCount kernel_width,
                                   vImage_Flags flags) {
    if (kernel == NULL)
        return kvImageNullPointerArgument;
    if (kernel_height == 0 || kernel_width == 0 ||
        (kernel_height & 1) == 0 || (kernel_width & 1) == 0)
        return kvImageInvalidKernelSize;
    vImage_Error error = PomletValidateBuffer(src, 16, 1);
    if (error != kvImageNoError)
        return error;
    error = PomletValidateBuffer(dest, 16, 1);
    if (error != kvImageNoError)
        return error;
    if (srcOffsetToROI_X > src->width || dest->width > src->width - srcOffsetToROI_X ||
        kernel_width - 1 > src->width - srcOffsetToROI_X - dest->width ||
        srcOffsetToROI_Y > src->height || dest->height > src->height - srcOffsetToROI_Y ||
        kernel_height - 1 > src->height - srcOffsetToROI_Y - dest->height)
        return kvImageRoiLargerThanInputBuffer;
    if (dest->width == 0 || dest->height == 0)
        return kvImageNoError;

    for (vImagePixelCount y = 0; y < dest->height; ++y) {
        float *destination = (float *)((unsigned char *)dest->data + y * dest->rowBytes);
        for (vImagePixelCount x = 0; x < dest->width; ++x) {
            for (unsigned int channel = 0; channel < 4; ++channel) {
                float maximum = -FLT_MAX;
                for (vImagePixelCount ky = 0; ky < kernel_height; ++ky) {
                    const float *source = (const float *)((const unsigned char *)src->data +
                        (srcOffsetToROI_Y + y + ky) * src->rowBytes);
                    for (vImagePixelCount kx = 0; kx < kernel_width; ++kx) {
                        float value = source[(srcOffsetToROI_X + x + kx) * 4 + channel] +
                                      kernel[ky * kernel_width + kx];
                        if (value > maximum)
                            maximum = value;
                    }
                }
                destination[x * 4 + channel] = maximum;
            }
        }
    }

    return 0;
}

static vImage_Error PomletValidate8888Buffers(const vImage_Buffer *src,
                                             const vImage_Buffer *dest) {
    vImage_Error error = PomletValidateBuffer(src, 4, 1);
    if (error != kvImageNoError)
        return error;
    error = PomletValidateBuffer(dest, 4, 1);
    if (error != kvImageNoError)
        return error;
    if (src->width != dest->width || src->height != dest->height)
        return kvImageBufferSizeMismatch;
    return kvImageNoError;
}

vImage_Error vImagePremultiplyData_RGBA8888(const vImage_Buffer *src,
                                            const vImage_Buffer *dest,
                                            vImage_Flags flags) {
    (void)flags;
    vImage_Error error = PomletValidate8888Buffers(src, dest);
    if (error != 0) return error;
    if (src->width == 0 || src->height == 0) return kvImageNoError;
    for (vImagePixelCount y = 0; y < src->height; ++y) {
        const uint8_t *input = (const uint8_t *)src->data + y * src->rowBytes;
        uint8_t *output = (uint8_t *)dest->data + y * dest->rowBytes;
        for (vImagePixelCount x = 0; x < src->width; ++x) {
            uint8_t alpha = input[x * 4 + 3];
            for (unsigned channel = 0; channel < 3; ++channel)
                output[x * 4 + channel] = (uint8_t)((input[x * 4 + channel] * alpha + 127) / 255);
            output[x * 4 + 3] = alpha;
        }
    }
    return 0;
}

vImage_Error vImageUnpremultiplyData_RGBA8888(const vImage_Buffer *src,
                                              const vImage_Buffer *dest,
                                              vImage_Flags flags) {
    (void)flags;
    vImage_Error error = PomletValidate8888Buffers(src, dest);
    if (error != 0) return error;
    if (src->width == 0 || src->height == 0) return kvImageNoError;
    for (vImagePixelCount y = 0; y < src->height; ++y) {
        const uint8_t *input = (const uint8_t *)src->data + y * src->rowBytes;
        uint8_t *output = (uint8_t *)dest->data + y * dest->rowBytes;
        for (vImagePixelCount x = 0; x < src->width; ++x) {
            uint8_t alpha = input[x * 4 + 3];
            for (unsigned channel = 0; channel < 3; ++channel) {
                unsigned value = alpha == 0 ? 0 : (input[x * 4 + channel] * 255u + alpha / 2) / alpha;
                output[x * 4 + channel] = (uint8_t)(value > 255 ? 255 : value);
            }
            output[x * 4 + 3] = alpha;
        }
    }
    return 0;
}

vImage_Error vImageVerticalReflect_ARGB8888(const vImage_Buffer *src,
                                           const vImage_Buffer *dest,
                                           vImage_Flags flags) {
    (void)flags;
    vImage_Error error = PomletValidate8888Buffers(src, dest);
    if (error != 0) return error;
    if (Pomlet8888BuffersOverlap(src, dest))
        return kvImageOutOfPlaceOperationRequired;
    if (src->width == 0 || src->height == 0)
        return kvImageNoError;
    size_t pixelBytes = src->width * 4;
    for (vImagePixelCount y = 0; y < src->height; ++y) {
        const uint8_t *input = (const uint8_t *)src->data + (src->height - y - 1) * src->rowBytes;
        uint8_t *output = (uint8_t *)dest->data + y * dest->rowBytes;
        memcpy(output, input, pixelBytes);
    }
    return 0;
}

vImage_Error vImageHistogramCalculation_ARGB8888(const vImage_Buffer *src,
                                                  vImagePixelCount *histogram[4],
                                                  vImage_Flags flags) {
    (void)flags;
    vImage_Error error = PomletValidateBuffer(src, 4, 1);
    if (error != kvImageNoError)
        return error;
    if (histogram == NULL)
        return kvImageNullPointerArgument;
    for (unsigned channel = 0; channel < 4; ++channel) {
        if (!histogram[channel])
            return -21766;
        memset(histogram[channel], 0, 256 * sizeof(vImagePixelCount));
    }
    if (src->width == 0 || src->height == 0) return kvImageNoError;
    for (vImagePixelCount y = 0; y < src->height; ++y) {
        const uint8_t *row = (const uint8_t *)src->data + y * src->rowBytes;
        for (vImagePixelCount x = 0; x < src->width; ++x)
            for (unsigned channel = 0; channel < 4; ++channel)
                ++histogram[channel][row[x * 4 + channel]];
    }
    return 0;
}

// Rotates about the buffer centres. rotationConstant counts counter-clockwise quarter turns; dest pixels that map outside
// src get backColor.
vImage_Error vImageRotate90_ARGB8888(const vImage_Buffer *src,
                                     const vImage_Buffer *dest,
                                     uint8_t rotationConstant,
                                     const Pixel_8888 backColor,
                                     vImage_Flags flags) {
    (void)flags;
    vImage_Error error = PomletValidateBuffer(src, 4, 1);
    if (error != kvImageNoError)
        return error;
    error = PomletValidateBuffer(dest, 4, 1);
    if (error != kvImageNoError)
        return error;
    if (backColor == NULL)
        return kvImageNullPointerArgument;
    if (rotationConstant > 3)
        return kvImageInvalidParameter;
    if (Pomlet8888BuffersOverlap(src, dest))
        return kvImageOutOfPlaceOperationRequired;

    // Coordinates are doubled offsets from the centre so that half-pixel centres stay integral.
    for (vImagePixelCount y = 0; y < dest->height; ++y) {
        uint8_t *output = (uint8_t *)dest->data + y * dest->rowBytes;
        for (vImagePixelCount x = 0; x < dest->width; ++x) {
            int64_t dx = 2 * (int64_t)x - ((int64_t)dest->width - 1);
            int64_t dy = 2 * (int64_t)y - ((int64_t)dest->height - 1);
            int64_t sx = dx, sy = dy;
            switch (rotationConstant) {
            case 1: sx = -dy; sy = dx; break;
            case 2: sx = -dx; sy = -dy; break;
            case 3: sx = dy; sy = -dx; break;
            }

            int64_t column = sx + (int64_t)src->width - 1;
            int64_t row = sy + (int64_t)src->height - 1;
            column = column < 0 ? -1 : column / 2;
            row = row < 0 ? -1 : row / 2;

            const uint8_t *pixel = backColor;
            if (column >= 0 && row >= 0 && column < (int64_t)src->width && row < (int64_t)src->height)
                pixel = (const uint8_t *)src->data + row * src->rowBytes + column * 4;
            memcpy(output + x * 4, pixel, 4);
        }
    }
    return kvImageNoError;
}

// Each pixel is a row vector of its four channels in memory order: out[j] = (sum_i (in[i] + pre[i]) * matrix[i*4+j] +
// post[j]) / divisor, saturated to 0...255.
vImage_Error vImageMatrixMultiply_ARGB8888(const vImage_Buffer *src,
                                           const vImage_Buffer *dest,
                                           const int16_t matrix[4 * 4],
                                           int32_t divisor,
                                           const int16_t *pre_bias,
                                           const int32_t *post_bias,
                                           vImage_Flags flags) {
    (void)flags;
    vImage_Error error = PomletValidate8888Buffers(src, dest);
    if (error != kvImageNoError)
        return error;
    if (matrix == NULL)
        return kvImageNullPointerArgument;
    if (divisor == 0)
        return kvImageInvalidParameter;

    for (vImagePixelCount y = 0; y < src->height; ++y) {
        const uint8_t *input = (const uint8_t *)src->data + y * src->rowBytes;
        uint8_t *output = (uint8_t *)dest->data + y * dest->rowBytes;
        for (vImagePixelCount x = 0; x < src->width; ++x) {
            int64_t in[4];
            for (unsigned i = 0; i < 4; ++i)
                in[i] = input[x * 4 + i] + (pre_bias ? pre_bias[i] : 0);

            for (unsigned j = 0; j < 4; ++j) {
                int64_t sum = post_bias ? post_bias[j] : 0;
                for (unsigned i = 0; i < 4; ++i)
                    sum += in[i] * matrix[i * 4 + j];
                sum /= divisor;
                output[x * 4 + j] = sum < 0 ? 0 : sum > 255 ? 255 : (uint8_t)sum;
            }
        }
    }
    return kvImageNoError;
}
