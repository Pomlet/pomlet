#define CORECRYPTO_DONOT_USE_TRANSPARENT_UNION
#include <corecrypto/ccec.h>
#include <corecrypto/ccrng.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static double seconds(void)
{
    mach_timebase_info_data_t scale;
    mach_timebase_info(&scale);
    return (double)mach_absolute_time() * scale.numer / scale.denom / 1e9;
}

static int check(ccec_const_cp_t cp, unsigned bits, struct ccrng_state *rng)
{
    ccec_full_ctx_decl_cp(cp, first);
    ccec_full_ctx_decl_cp(cp, second);
    unsigned char left[80] = {0}, right[80] = {0};
    size_t leftSize = sizeof(left), rightSize = sizeof(right);
    double start = seconds();
    int status = ccec_generate_key(cp, rng, first);
    if (!status)
        status = ccec_generate_key(cp, rng, second);
    int distinct = !status && memcmp(ccec_ctx_x(first), ccec_ctx_x(second),
                                     ccec_ccn_size(cp)) != 0;
    if (!status)
        status = ccecdh_compute_shared_secret(first, (ccec_pub_ctx_t)second,
                                             &leftSize, left, rng);
    if (!status)
        status = ccecdh_compute_shared_secret(second, (ccec_pub_ctx_t)first,
                                             &rightSize, right, rng);
    int equal = !status && leftSize > 0 && leftSize <= sizeof(left) &&
                leftSize == rightSize && memcmp(left, right, leftSize) == 0;
    printf("ECDH P%u status=%d distinctPublicKeys=%d agreement=%d seconds=%.3f\n",
           bits, status, distinct, equal, seconds() - start);
    memset(first, 0, ccec_full_ctx_size(ccec_ccn_size(cp)));
    memset(second, 0, ccec_full_ctx_size(ccec_ccn_size(cp)));
    memset(left, 0, sizeof(left));
    memset(right, 0, sizeof(right));
    return !distinct || !equal;
}

int main(void)
{
    setbuf(stdout, NULL);
    alarm(20);
    int error = 0;
    struct ccrng_state *rng = ccrng(&error);
    if (!rng || error)
        return 1;
    int failures = check(ccec_cp_192(), 192, rng);
    failures += check(ccec_cp_224(), 224, rng);
    failures += check(ccec_cp_256(), 256, rng);
    failures += check(ccec_cp_384(), 384, rng);
    failures += check(ccec_cp_521(), 521, rng);
    return failures ? 1 : 0;
}
