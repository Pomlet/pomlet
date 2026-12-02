// CFLAGS: -framework Accelerate
// Copyright (C) 2026 Darling developers
//
// vImageConvert_420Yp8_CbCr8ToARGB8888 with a conversion from vImageConvert_YpCbCrToARGB_GenerateConversion,
// vImageRotate90_ARGB8888 and vImageMatrixMultiply_ARGB8888. Expected values follow the documented formulas: the
// ITU-R BT.601 matrix over the video range (Y' 16...235, CbCr 128 +- 112), the kRotate constants as counter-clockwise
// quarter turns about the centre, and p' = p * M / divisor with saturation.
#include <Accelerate/Accelerate.h>
#include <stdio.h>
#include <string.h>

static int g_failures;

#define CHECK(cond) do { if (!(cond)) { printf("FAIL %d: %s\n", __LINE__, #cond); g_failures++; } } while (0)

static int near(int value, int expected) {
	return value >= expected - 1 && value <= expected + 1;
}

static void testYpCbCr(void) {
	vImage_YpCbCrPixelRange range = { 16, 128, 235, 240, 255, 0, 255, 0 };
	vImage_YpCbCrToARGB info;
	CHECK(vImageConvert_YpCbCrToARGB_GenerateConversion(kvImage_YpCbCrToARGBMatrix_ITU_R_601_4, &range, &info,
	                                                     kvImage420Yp8_CbCr8, kvImageARGB8888, kvImageNoFlags) == kvImageNoError);
	CHECK(kvImage_YpCbCrToARGBMatrix_ITU_R_601_4->Cr_R > 1.40f && kvImage_YpCbCrToARGBMatrix_ITU_R_601_4->Cb_B > 1.77f);

	// A 4x2 image: the left 2x2 block is grey (Y' 16 and 235, no chroma), the right block is red at full Cr.
	uint8_t luma[2][4] = { { 16, 235, 81, 81 }, { 126, 126, 81, 81 } };
	uint8_t chroma[1][4] = { { 128, 128, 90, 240 } };
	uint8_t out[2][16];
	vImage_Buffer yp = { luma, 2, 4, 4 }, cbcr = { chroma, 1, 2, 4 }, dest = { out, 2, 4, 16 };
	CHECK(vImageConvert_420Yp8_CbCr8ToARGB8888(&yp, &cbcr, &dest, &info, NULL, 200, kvImageNoFlags) == kvImageNoError);

	CHECK(out[0][0] == 200 && out[0][1] == 0 && out[0][2] == 0 && out[0][3] == 0);
	CHECK(out[0][4] == 200 && out[0][5] == 255 && out[0][6] == 255 && out[0][7] == 255);
	CHECK(near(out[1][1], 128) && near(out[1][2], 128) && near(out[1][3], 128));

	// Y' 81, Cb 90, Cr 240: R = 75.6 + 1.402 * 127.5 = 254, G = 75.6 - 0.714 * 127.5 + 0.344 * 43.3 = 0, B = 75.6 - 1.772 * 43.3 = 0.
	CHECK(near(out[0][9], 254) && near(out[0][10], 0) && near(out[0][11], 0));
	CHECK(memcmp(out[0] + 8, out[1] + 12, 4) == 0);

	// permuteMap picks dest channels from {alpha, R, G, B}: {3, 2, 1, 0} is BGRA.
	uint8_t bgra[4] = { 3, 2, 1, 0 };
	CHECK(vImageConvert_420Yp8_CbCr8ToARGB8888(&yp, &cbcr, &dest, &info, bgra, 200, kvImageNoFlags) == kvImageNoError);
	CHECK(near(out[0][8], 0) && near(out[0][10], 254) && out[0][11] == 200);

	CHECK(vImageConvert_YpCbCrToARGB_GenerateConversion(kvImage_YpCbCrToARGBMatrix_ITU_R_601_4, &range, &info,
	                                                     kvImage420Yp8_CbCr8, kvImageARGB16U, kvImageNoFlags) == kvImageUnsupportedConversion);
}

static void testRotate(void) {
	// A 2x1 image [A B] turned a quarter counter-clockwise becomes 1x2 [B; A]; clockwise [A; B].
	uint8_t source[8] = { 1, 1, 1, 1, 2, 2, 2, 2 };
	uint8_t out[2][4];
	Pixel_8888 back = { 9, 9, 9, 9 };
	vImage_Buffer src = { source, 1, 2, 8 }, dest = { out, 2, 1, 4 };

	CHECK(vImageRotate90_ARGB8888(&src, &dest, kRotate90DegreesCounterClockwise, back, kvImageNoFlags) == kvImageNoError);
	CHECK(out[0][0] == 2 && out[1][0] == 1);
	CHECK(vImageRotate90_ARGB8888(&src, &dest, kRotate90DegreesClockwise, back, kvImageNoFlags) == kvImageNoError);
	CHECK(out[0][0] == 1 && out[1][0] == 2);

	// 180 degrees into a wider buffer: the image stays centred and the uncovered columns get the background.
	uint8_t wide[16];
	vImage_Buffer wideDest = { wide, 1, 4, 16 };
	CHECK(vImageRotate90_ARGB8888(&src, &wideDest, kRotate180DegreesClockwise, back, kvImageNoFlags) == kvImageNoError);
	CHECK(wide[0] == 9 && wide[4] == 2 && wide[8] == 1 && wide[12] == 9);

	CHECK(vImageRotate90_ARGB8888(&src, &dest, 4, back, kvImageNoFlags) == kvImageInvalidParameter);
}

static void testMatrix(void) {
	// Swap the first two channels, halve the third, keep the fourth, with rounding post-bias and saturation.
	int16_t matrix[16] = {
		0, 256, 0, 0,
		256, 0, 0, 0,
		0, 0, 128, 0,
		0, 0, 0, 512,
	};
	int32_t post[4] = { 128, 128, 128, 128 };
	uint8_t pixels[8] = { 10, 20, 31, 200, 255, 0, 255, 100 };
	vImage_Buffer buffer = { pixels, 1, 2, 8 };
	CHECK(vImageMatrixMultiply_ARGB8888(&buffer, &buffer, matrix, 256, NULL, post, kvImageNoFlags) == kvImageNoError);
	CHECK(pixels[0] == 20 && pixels[1] == 10 && pixels[2] == 16 && pixels[3] == 255);
	CHECK(pixels[4] == 0 && pixels[5] == 255 && pixels[6] == 128 && pixels[7] == 200);

	int16_t pre[4] = { -10, 0, 0, 0 };
	uint8_t one[4] = { 10, 0, 0, 0 };
	vImage_Buffer single = { one, 1, 1, 4 };
	CHECK(vImageMatrixMultiply_ARGB8888(&single, &single, matrix, 256, pre, NULL, kvImageNoFlags) == kvImageNoError);
	CHECK(one[1] == 0);
	CHECK(vImageMatrixMultiply_ARGB8888(&single, &single, matrix, 0, NULL, NULL, kvImageNoFlags) == kvImageInvalidParameter);
}

int main(void) {
	testYpCbCr();
	testRotate();
	testMatrix();

	printf(g_failures ? "FAILED\n" : "PASS\n");
	return g_failures ? 1 : 0;
}
