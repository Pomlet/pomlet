// Strict LZFSE decoding for the asset catalog reader.
#include <stdbool.h>
#include <stdlib.h>

#include "lzfse_internal.h"

// Decodes `length` bytes into `destination`, which has room for `expected + 1`
// bytes. The spare byte catches streams that expand past `expected`.
bool oriel_asset_lzfse_decode_exact(uint8_t* destination, size_t expected,
    const uint8_t* source, size_t length)
{
    lzfse_decoder_state* state = calloc(1, sizeof(*state));
    if (!state)
        return false;

    state->src = state->src_begin = source;
    state->src_end = source + length;
    state->dst = state->dst_begin = destination;
    state->dst_end = destination + expected + 1;

    bool exact = lzfse_decode(state) == LZFSE_STATUS_OK && state->end_of_stream
        && state->src == state->src_end && state->dst == destination + expected;
    free(state);
    return exact;
}
