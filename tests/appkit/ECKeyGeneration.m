#define CORECRYPTO_DONOT_USE_TRANSPARENT_UNION
#include <corecrypto/ccec.h>
#include <corecrypto/ccrng.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static volatile sig_atomic_t calls;
static int failingRandom(struct ccrng_state *rng, size_t count, void *output)
{
    ++calls;
    return -1;
}

struct ScriptedRandom {
    struct ccrng_state base;
    const cc_unit *order;
    unsigned calls;
};

static int scriptedRandom(struct ccrng_state *base, size_t count, void *output)
{
    struct ScriptedRandom *rng=(struct ScriptedRandom *)base;
    memset(output,0,count);
    if (++rng->calls == 2)
        memcpy(output,rng->order,count);
    else if (rng->calls == 3)
        ((cc_unit *)output)[0]=1;
    return 0;
}

static int checkSampling(ccec_const_cp_t cp, unsigned bits)
{
    const struct cczp *field=(const struct cczp *)cp;
    unsigned n=field->n;
    const cc_unit *data=CCZP_PRIME(field);
    struct ScriptedRandom rng={ .base.generate=scriptedRandom, .order=data+6*n+1 };
    ccec_full_ctx_decl_cp(cp,key);
    int status=ccec_generate_key(cp,&rng.base,key);
    // Scalar one must produce the public generator point after rejecting
    // the scripted zero and subgroup-order candidates.
    int valid=status==0 && rng.calls==3 &&
        memcmp(ccec_ctx_x(key),data+4*n+1,n*sizeof(cc_unit))==0 &&
        memcmp(ccec_ctx_y(key),data+5*n+1,n*sizeof(cc_unit))==0;
    printf("KEYGEN P%u rejectionSampling=%d calls=%u\n",bits,valid,rng.calls);
    memset(key,0,ccec_full_ctx_size(ccec_ccn_size(cp)));
    return !valid;
}

static void expired(int signal)
{
    if (!calls)
        write(STDOUT_FILENO, "KEYGEN timeout without RNG call\n",
            sizeof("KEYGEN timeout without RNG call\n")-1);
    _exit(1);
}

int main(void)
{
    setbuf(stdout, NULL);
    signal(SIGALRM, expired);
    alarm(5);
    ccec_const_cp_t cp = ccec_cp_256();
    ccec_full_ctx_decl_cp(cp, key);
    struct ccrng_state rng = { .generate = failingRandom };
    int status = ccec_generate_key(cp, &rng, key);
    printf("KEYGEN RNG FAILURE status=%d calls=%d\n", status, (int)calls);
    if (status == 0 || calls != 1)
        return 1;
    int failures=checkSampling(ccec_cp_192(),192);
    failures+=checkSampling(ccec_cp_224(),224);
    failures+=checkSampling(ccec_cp_256(),256);
    failures+=checkSampling(ccec_cp_384(),384);
    failures+=checkSampling(ccec_cp_521(),521);
    return failures ? 1 : 0;
}
