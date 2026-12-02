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


// VImage operations Office calls that the rest of vImage lacks.

#include <Accelerate/vImage.h>
#include <float.h>
#include <stdint.h>
#include <string.h>

static vImage_Error OrielValidateBuffer(const vImage_Buffer *buffer, size_t bytesPerPixel, int requireData) {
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

static int Oriel8888BuffersOverlap(const vImage_Buffer *src, const vImage_Buffer *dest) {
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
    vImage_Error error = OrielValidateBuffer(src, 16, 1);
    if (error != kvImageNoError)
        return error;
    error = OrielValidateBuffer(dest, 16, 1);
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

static vImage_Error OrielValidate8888Buffers(const vImage_Buffer *src,
                                             const vImage_Buffer *dest) {
    vImage_Error error = OrielValidateBuffer(src, 4, 1);
    if (error != kvImageNoError)
        return error;
    error = OrielValidateBuffer(dest, 4, 1);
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
    vImage_Error error = OrielValidate8888Buffers(src, dest);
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
    vImage_Error error = OrielValidate8888Buffers(src, dest);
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
    vImage_Error error = OrielValidate8888Buffers(src, dest);
    if (error != 0) return error;
    if (Oriel8888BuffersOverlap(src, dest))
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
    vImage_Error error = OrielValidateBuffer(src, 4, 1);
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
