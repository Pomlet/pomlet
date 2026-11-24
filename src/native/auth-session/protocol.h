/* Private system-browser session transport. Never log frame contents. */
#pragma once

#define OA_VERSION 1u
#define OA_MAX_PAYLOAD (128u * 1024u)

/* Every frame starts with payload bytes, opcode, identifier (three BE u32s).
 * A connection represents one session; identifiers are echoed in replies. */
enum oa_opcode {
    OA_START = 1, /* version, flags, X11 parent, URL bytes, scheme bytes (5 u32),
                  * followed by URL and callback scheme UTF-8 without NUL. */
    OA_CANCEL = 2, /* empty */
    OA_STARTED = 101, /* one oa_start_status u32 */
    OA_COMPLETE = 102, /* status u32: 0=success plus callback URI, 1=canceled */
};

enum oa_start_status {
    OA_START_OK = 0,
    OA_START_UNAVAILABLE = 1,
    OA_START_EPHEMERAL_UNSUPPORTED = 2,
    OA_START_INVALID = 3,
    OA_START_BUSY = 4,
};

#define OA_FLAG_EPHEMERAL 1u
