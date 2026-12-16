#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Synchronous callback. The matched term is only borrowed during the call.
typedef void (*PFHit)(void *, const uint8_t *, size_t, int32_t, int32_t, int32_t);
// Low bits: neutral 0, positive 1, negative 2, ambiguous 3.
// Flags: sarcasm 4, quotation 8, contrast 16. Invalid UTF-8 returns -1.
int32_t pf_predict_v1(const uint8_t *, size_t, int32_t, void *, PFHit);

#ifdef __cplusplus
}
#endif
