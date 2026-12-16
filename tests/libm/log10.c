// Copyright (C) 2026 Lubos Dolezel
//
// log10() (C99 7.12.6.8) on exact powers of ten and two: powers of ten give
// their exponent exactly, powers of two the correctly rounded value (IEEE 754-2008
// 9.2 recommends correct rounding), so log10(2^k) / log10(2) truncates to k.
// Zero, negative, infinite and NaN arguments follow F.9.3.8.
//   clang -o /tmp/libm-log10 tests/libm/log10.c   (run inside Darling; any arch)
// Exits non-zero on failure.
#include <math.h>
#include <stdio.h>

static int fail;

// Called through a pointer, so that the compiler can't fold the calls.
static double (*volatile log10_d)(double) = log10;

static void check(double x, double expected)
{
	double r = log10_d(x);
	int ok = (isnan(expected) ? isnan(r) : r == expected && signbit(r) == signbit(expected));
	printf("%s: log10(%a) = %a, expected %a\n", ok ? "PASS" : "FAIL", x, r, expected);
	fail |= !ok;
}

int main(void)
{
	double p = 1;
	for (int n = 0; n <= 22; n++, p *= 10)
		check(p, n);
	check(1e-1, -1);
	check(1e-5, -5);

	// Correctly rounded log10(2^k), from 80-digit decimal arithmetic.
	static const struct { int k; double value; } twos[] = {
		{ 1, 0x1.34413509f79ffp-2 },    { 3, 0x1.ce61cf8ef36fep-1 },
		{ 11, 0x1.a7d9a8edb47bfp+1 },   { 13, 0x1.f4e9f6303263ep+1 },
		{ 24, 0x1.ce61cf8ef36fep+2 },   { 53, 0x1.fe8bffd88220ep+3 },
		{ 64, 0x1.34413509f79ffp+4 },   { 100, 0x1.e1a5e2df92e9ep+4 },
		{ -1, -0x1.34413509f79ffp-2 },  { -11, -0x1.a7d9a8edb47bfp+1 },
		{ 1023, 0x1.33f424bcb5220p+8 }, { -1074, -0x1.434e6420f4374p+8 },
	};
	for (unsigned i = 0; i < sizeof twos / sizeof twos[0]; i++)
		check(ldexp(1, twos[i].k), twos[i].value);

	int truncated = 0;
	for (int k = 1; k <= 64; k++)
		truncated += (int)(log10_d(ldexp(1, k)) / log10_d(2)) != k;
	printf("%s: log10(2^k) / log10(2) truncates to k for k = 1..64 (%d wrong)\n", truncated ? "FAIL" : "PASS", truncated);
	fail |= truncated != 0;

	check(1, 0);
	check(0, -INFINITY);
	check(-0.0, -INFINITY);
	check(INFINITY, INFINITY);
	check(-1, NAN);
	check(-INFINITY, NAN);
	check(NAN, NAN);
	return fail;
}
