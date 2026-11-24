/* Inspect a generated compositor screenshot using the engine's Cairo build. */
#include <cairo.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv)
{
    if (argc != 3)
        return 2;
    char *end;
    errno = 0;
    unsigned long color = strtoul(argv[2], &end, 0);
    if (errno || !*argv[2] || *end || color > 0xffffff)
        return 2;
    cairo_surface_t *surface = cairo_image_surface_create_from_png(argv[1]);
    cairo_format_t format = cairo_image_surface_get_format(surface);
    int width = cairo_image_surface_get_width(surface), height = cairo_image_surface_get_height(surface);
    if (cairo_surface_status(surface) != CAIRO_STATUS_SUCCESS || width <= 0 || height <= 0 ||
        (uint64_t)width * height > 32000000 ||
        (format != CAIRO_FORMAT_ARGB32 && format != CAIRO_FORMAT_RGB24)) {
        cairo_surface_destroy(surface);
        return 1;
    }
    const unsigned char *data = cairo_image_surface_get_data(surface);
    int stride = cairo_image_surface_get_stride(surface);
    unsigned long count = 0;
    for (int y = 0; y < height; ++y) {
        const uint32_t *row = (const uint32_t *)(data + y * stride);
        for (int x = 0; x < width; ++x)
            count += (row[x] & 0xffffff) == color &&
                (format == CAIRO_FORMAT_RGB24 || (row[x] >> 24) == 255);
    }
    cairo_surface_destroy(surface);
    printf("%lu\n", count);
    return 0;
}
