// The Rust AES-GCM core (crypto/). Rust has a Darwin std only for x86_64, so
// other slices get no cryptography and their operations fail.

#include <stddef.h>
#include <stdint.h>

enum {
	PomletSFCryptoOK = 0,
	PomletSFCryptoBadArgument = 1,
	PomletSFCryptoNotAuthentic = 2,
	PomletSFCryptoFailed = 3,
};

#define POMLET_SF_IV_LENGTH 12
#define POMLET_SF_TAG_LENGTH 16

#ifdef __x86_64__
int pomlet_sf_random(uint8_t* out, size_t len);
int pomlet_sf_gcm_seal(const uint8_t* key, size_t key_len, const uint8_t* aad, size_t aad_len,
	const uint8_t* input, size_t len, uint8_t* output, uint8_t* iv, uint8_t* tag);
int pomlet_sf_gcm_open(const uint8_t* key, size_t key_len, const uint8_t* aad, size_t aad_len,
	const uint8_t* iv, size_t iv_len, const uint8_t* input, size_t len,
	const uint8_t* tag, size_t tag_len, uint8_t* output);
#else
static inline int pomlet_sf_random(uint8_t* out, size_t len) { return PomletSFCryptoFailed; }
static inline int pomlet_sf_gcm_seal(const uint8_t* key, size_t key_len, const uint8_t* aad, size_t aad_len,
	const uint8_t* input, size_t len, uint8_t* output, uint8_t* iv, uint8_t* tag) { return PomletSFCryptoFailed; }
static inline int pomlet_sf_gcm_open(const uint8_t* key, size_t key_len, const uint8_t* aad, size_t aad_len,
	const uint8_t* iv, size_t iv_len, const uint8_t* input, size_t len,
	const uint8_t* tag, size_t tag_len, uint8_t* output) { return PomletSFCryptoFailed; }
#endif

#ifdef __OBJC__
#import <Foundation/Foundation.h>

#define POMLET_SF_AES256_KEY_LENGTH 32

// Sets *error (if error is not NULL) to the SFCryptoServicesErrorDomain error for a failed status.
__attribute__((visibility("hidden"))) void PomletSFSetError(NSError** error, int status);
#endif
