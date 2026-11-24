#import <Foundation/Foundation.h>
#define CORECRYPTO_DONOT_USE_TRANSPARENT_UNION
#include <corecrypto/ccec.h>
#include <stdio.h>
#include <string.h>

// Public NIST generator points from OpenSSL's explicit curve parameters.
static const struct {
    unsigned bits;
    ccec_const_cp_t (*curve)(void);
    const char *hex;
} cases[] = {
    {192, ccec_cp_192, "04188da80eb03090f67cbf20eb43a18800f4ff0afd82ff101207192b95ffc8da78631011ed6b24cdd573f977a11e794811"},
    {224, ccec_cp_224, "04b70e0cbd6bb4bf7f321390b94a03c1d356c21122343280d6115c1d21bd376388b5f723fb4c22dfe6cd4375a05a07476444d5819985007e34"},
    {256, ccec_cp_256, "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5"},
    {384, ccec_cp_384, "04aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab73617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f"},
    {521, ccec_cp_521, "0400c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16650"},
};

int main(void) {
    unsigned failures = 0;
    for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        ccec_const_cp_t cp = cases[i].curve();
        unsigned char point[160], exported[160], padded[160];
        size_t size = strlen(cases[i].hex) / 2;
        for (size_t j = 0; j < size; j++) {
            unsigned byte;
            sscanf(cases[i].hex + 2 * j, "%2x", &byte);
            point[j] = byte;
        }

        ccec_pub_ctx_decl_cp(cp, key);
        int status = ccec_import_pub(cp, size, point, key);
        BOOL roundtrip = NO;
        if (status == 0 && ccec_export_pub_size(key) == size) {
            ccec_export_pub(key, exported);
            roundtrip = memcmp(point, exported, size) == 0;
        }

        BOOL reject = ccec_import_pub(cp, 0, point, key) != 0 &&
            ccec_import_pub(cp, size - 1, point, key) != 0;
        point[0] = 3;
        reject &= ccec_import_pub(cp, size, point, key) != 0;
        point[0] = 4;
        size_t limbSize = ccec_ccn_size(cp);
        size_t fieldSize = (cases[i].bits + 7) / 8;
        if (limbSize != fieldSize) {
            memset(padded, 0, sizeof(padded));
            padded[0] = 4;
            memcpy(padded + 1 + limbSize - fieldSize, point + 1, fieldSize);
            memcpy(padded + 1 + 2 * limbSize - fieldSize, point + 1 + fieldSize, fieldSize);
            reject &= ccec_import_pub(cp, 1 + 2 * limbSize, padded, key) != 0;
        }

        printf("P%u: import=%d bytes=%zu roundtrip=%d rejectsInvalidEncoding=%d\n",
               cases[i].bits, status, size, roundtrip, reject);
        failures += status != 0 || !roundtrip || !reject;
    }
    return failures ? 2 : 0;
}
