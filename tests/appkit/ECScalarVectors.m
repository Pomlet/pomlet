// Public scalar multiplication vectors independently calculated with affine
// arithmetic and Python integers from the NIST generators in ECPointImport.
#define CORECRYPTO_DONOT_USE_TRANSPARENT_UNION
#include <corecrypto/ccec.h>
#include <corecrypto/ccrng.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static const struct {
    ccec_const_cp_t (*curve)(void);
    unsigned bits;
    const char *scalar;
    const char *point;
} cases[] = {
    {ccec_cp_192, 192, "2", "04dafebf5828783f2ad35534631588a3f629a70fb16982a888dd6bda0d993da0fa46b27bbc141b868f59331afa5c7e93ab"},
    {ccec_cp_192, 192, "3", "0476e32a2557599e6edcd283201fb2b9aadfd0d359cbb263da782c37e372ba4520aa62e0fed121d49ef3b543660cfd05fd"},
    {ccec_cp_192, 192, "400000000000000000000000000000000123456789abcdef", "0429a3743d81725315206fc6a33f93e48d54e78ea75066a38cc7372c9e36df7a8e44cd5a1b6efef467afe69beee2eaa342"},
    {ccec_cp_224, 224, "2", "04706a46dc76dcb76798e60e6d89474788d16dc18032d268fd1a704fa61c2b76a7bc25e7702a704fa986892849fca629487acf3709d2e4e8bb"},
    {ccec_cp_224, 224, "3", "04df1b1d66a551d0d31eff822558b9d2cc75c2180279fe0d08fd896d04a3f7f03cadd0be444c0aa56830130ddf77d317344e1af3591981a925"},
    {ccec_cp_224, 224, "40000000000000000000000000000000000000000123456789abcdef", "04124000a94121a99204dda1bcf53a023c706e380d84d7ad8eed859de9935ee1613447cfd892c0f50c670296a24e22824a47e06d47343a3c20"},
    {ccec_cp_256, 256, "2", "047cf27b188d034f7e8a52380304b51ac3c08969e277f21b35a60b48fc4766997807775510db8ed040293d9ac69f7430dbba7dade63ce982299e04b79d227873d1"},
    {ccec_cp_256, 256, "3", "045ecbe4d1a6330a44c8f7ef951d4bf165e6c6b721efada985fb41661bc6e7fd6c8734640c4998ff7e374b06ce1a64a2ecd82ab036384fb83d9a79b127a27d5032"},
    {ccec_cp_256, 256, "4000000000000000000000000000000000000000000000000123456789abcdef", "04c1db5a214386769f06b22d9ac4787ec861a8c80665249b452712ab9b6184ec94dfbac9f2cadc63e52b96c51169ad6255e42811a31ff48385be9a487beeaca01c"},
    {ccec_cp_384, 384, "2", "0408d999057ba3d2d969260045c55b97f089025959a6f434d651d207d19fb96e9e4fe0e86ebe0e64f85b96a9c75295df618e80f1fa5b1b3cedb7bfe8dffd6dba74b275d875bc6cc43e904e505f256ab4255ffd43e94d39e22d61501e700a940e80"},
    {ccec_cp_384, 384, "3", "04077a41d4606ffa1464793c7e5fdc7d98cb9d3910202dcd06bea4f240d3566da6b408bbae5026580d02d7e5c70500c831c995f7ca0b0c42837d0bbe9602a9fc998520b41c85115aa5f7684c0edc111eacc24abd6be4b5d298b65f28600a2f1df1"},
    {ccec_cp_384, 384, "400000000000000000000000000000000000000000000000000000000000000000000000000000000123456789abcdef", "04a3bdea01ffa5943b4a2f2da3a872de60a32120eb826c234650b5f5eca7659f7419d7f738bca81cb3496686d5f31a9474cf3673c5d1cb2344cfa5eb6280e49d062a554b17a56e3b667dbbe13bd8625770c2a7f1ab366ccc0e5c87bb5101d253c6"},
    {ccec_cp_521, 521, "2", "0400433c219024277e7e682fcb288148c282747403279b1ccc06352c6e5505d769be97b3b204da6ef55507aa104a3a35c5af41cf2fa364d60fd967f43e3933ba6d783d00f4bb8cc7f86db26700a7f3eceeeed3f0b5c6b5107c4da97740ab21a29906c42dbbb3e377de9f251f6b93937fa99a3248f4eafcbe95edc0f4f71be356d661f41b02"},
    {ccec_cp_521, 521, "3", "0401a73d352443de29195dd91d6a64b5959479b52a6e5b123d9ab9e5ad7a112d7a8dd1ad3f164a3a4832051da6bd16b59fe21baeb490862c32ea05a5919d2ede37ad7d013e9b03b97dfa62ddd9979f86c6cab814f2f1557fa82a9d0317d2f8ab1fa355ceec2e2dd4cf8dc575b02d5aced1dec3c70cf105c9bc93a590425f588ca1ee86c0e5"},
    {ccec_cp_521, 521, "8000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000123456789abcdef", "040015fbd0107971b49b448bff84043b102818e696d261f19419262b0e8abb6d12ec4ebe8cb2aba11ed8082bf0c48ac11c10769645dbef4a44a574a70b72314bd45ac400f4c400b8f731c66f399ec24498870175e199c969378110f86739dff22ea8b179cee3b41c4b9e4bce954c9f3a521fe0227378c44b5bfff0302199181b7a7c7da616"}
};

struct PublicVectorRandom {
    struct ccrng_state base;
    const char *hex;
    unsigned calls;
};

static int publicScalar(struct ccrng_state *base, size_t count, void *output)
{
    struct PublicVectorRandom *rng = (struct PublicVectorRandom *)base;
    ++rng->calls;
    memset(output, 0, count);
    size_t length = strlen(rng->hex);
    for (size_t i = 0; i < length; ++i) {
        unsigned digit = 0;
        if (sscanf(rng->hex + length - 1 - i, "%1x", &digit) != 1 || i / 2 >= count)
            return -1;
        ((unsigned char *)output)[i / 2] |= digit << (4 * (i % 2));
    }
    return 0;
}

int main(void)
{
    setbuf(stdout, NULL);
    alarm(25);
    unsigned failures = 0;
    for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
        ccec_const_cp_t cp = cases[i].curve();
        ccec_full_ctx_decl_cp(cp, key);
        struct PublicVectorRandom rng = { .base.generate = publicScalar, .hex = cases[i].scalar };
        int status = ccec_generate_key(cp, &rng.base, key);
        unsigned char actual[160] = {0}, expected[160] = {0};
        size_t size = strlen(cases[i].point) / 2;
        for (size_t j = 0; j < size; ++j) {
            unsigned byte;
            sscanf(cases[i].point + 2 * j, "%2x", &byte);
            expected[j] = byte;
        }
        if (!status && ccec_export_pub_size((ccec_pub_ctx_t)key) == size)
            ccec_export_pub((ccec_pub_ctx_t)key, actual);
        int valid = !status && rng.calls == 1 && memcmp(actual, expected, size) == 0;
        printf("EC PUBLIC VECTOR P%u case=%u pass=%d\n", cases[i].bits, i % 3, valid);
        failures += !valid;
    }
    return failures ? 1 : 0;
}
