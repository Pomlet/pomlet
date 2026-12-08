// An image source made from a data provider decodes the provider's image, and a NULL
// provider makes no source.
// The PNG is built here (PNG specification, ISO/IEC 15948): 2x2 RGB, 8 bits,
// one stored (uncompressed) deflate block; the top row is red, black, the bottom black, white.
//   clang -framework CoreFoundation -framework ImageIO -framework CoreGraphics tests/imageio-data-provider-source.c -o /tmp/imageio-data-provider-source
// Exits non-zero on failure.
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

enum { W = 2, H = 2 };

static uint32_t crc32Update(uint32_t crc, const uint8_t *bytes, size_t length) {
	crc = ~crc;
	for (size_t i = 0; i < length; i++) {
		crc ^= bytes[i];
		for (int k = 0; k < 8; k++)
			crc = (crc >> 1) ^ (0xEDB88320u & (0u - (crc & 1)));
	}
	return ~crc;
}

static uint32_t adler32(const uint8_t *bytes, size_t length) {
	uint32_t a = 1, b = 0;
	for (size_t i = 0; i < length; i++) {
		a = (a + bytes[i]) % 65521;
		b = (b + a) % 65521;
	}
	return (b << 16) | a;
}

static size_t put32(uint8_t *p, uint32_t v) {
	p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v;
	return 4;
}

static size_t chunk(uint8_t *out, const char *type, const uint8_t *data, uint32_t length) {
	size_t n = put32(out, length);
	memcpy(out + n, type, 4);
	memcpy(out + n + 4, data, length);
	n += 4 + length;
	return n + put32(out + n, crc32Update(0, out + 4, 4 + length));
}

static size_t buildPNG(uint8_t *out) {
	static const uint8_t signature[8] = { 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n' };
	uint8_t ihdr[13] = { 0 };
	put32(ihdr, W);
	put32(ihdr + 4, H);
	ihdr[8] = 8;
	ihdr[9] = 2;

	uint8_t raw[H * (1 + W * 3)] = { 0, 255, 0, 0, 0, 255, 0, 0, 0, 0, 255, 255, 255, 255 };
	uint8_t idat[2 + 5 + sizeof(raw) + 4] = { 0x78, 0x01, 0x01, sizeof(raw), 0, (uint8_t) ~sizeof(raw), 0xFF };
	memcpy(idat + 7, raw, sizeof(raw));
	put32(idat + 7 + sizeof(raw), adler32(raw, sizeof(raw)));

	size_t n = 0;
	memcpy(out, signature, 8);
	n += 8;
	n += chunk(out + n, "IHDR", ihdr, sizeof(ihdr));
	n += chunk(out + n, "IDAT", idat, sizeof(idat));
	n += chunk(out + n, "IEND", NULL, 0);
	return n;
}

int main(void) {
	if (CGImageSourceCreateWithDataProvider(NULL, NULL) != NULL) {
		fprintf(stderr, "FAIL: a NULL provider made a source\n");
		return 1;
	}

	uint8_t png[256];
	CFDataRef data = CFDataCreate(NULL, png, buildPNG(png));
	CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
	CGImageSourceRef source = CGImageSourceCreateWithDataProvider(provider, NULL);
	CGDataProviderRelease(provider);
	if (source == NULL) {
		fprintf(stderr, "FAIL: no source from a PNG provider\n");
		return 1;
	}

	CFStringRef type = CGImageSourceGetType(source);
	if (type == NULL || !CFEqual(type, CFSTR("public.png")) || CGImageSourceGetCount(source) != 1) {
		fprintf(stderr, "FAIL: the source has the wrong type or count\n");
		return 1;
	}

	CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
	if (image == NULL || CGImageGetWidth(image) != W || CGImageGetHeight(image) != H) {
		fprintf(stderr, "FAIL: the provider's image did not decode at %dx%d\n", W, H);
		return 1;
	}

	uint8_t pixels[H][W][4] = { 0 };
	CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
	CGContextRef context = CGBitmapContextCreate(pixels, W, H, 8, W * 4, rgb, kCGImageAlphaPremultipliedLast);
	CGContextDrawImage(context, CGRectMake(0, 0, W, H), image);
	if (pixels[0][0][0] != 255 || pixels[0][0][1] != 0 || pixels[1][1][2] != 255) {
		fprintf(stderr, "FAIL: wrong pixels %u,%u,%u / %u,%u,%u\n", pixels[0][0][0], pixels[0][0][1],
		        pixels[0][0][2], pixels[1][1][0], pixels[1][1][1], pixels[1][1][2]);
		return 1;
	}

	CGContextRelease(context);
	CGColorSpaceRelease(rgb);
	CGImageRelease(image);
	CFRelease(source);
	CFRelease(data);
	printf("Data provider source: PASS\n");
	return 0;
}
