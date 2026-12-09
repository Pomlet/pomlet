/* Private Cocoa/native WebKit transport. Integers are big-endian, unsigned unless noted.
 * Header: payload byte count, opcode, identifier (three uint32_t values).
 * Payloads are bounded; strings are UTF-8 without a terminating NUL.
 * Never log frames: navigation URIs and HTML can contain authentication data.
 */
#ifndef DARLING_WEBVIEW_PROTOCOL_H
#define DARLING_WEBVIEW_PROTOCOL_H

#define DW_VERSION 12u
#define DW_MAX_HANDLE 256u /* bytes of a DW_TRANSIENT_FOR handle */
#define DW_MAX_PAYLOAD (16u * 1024u * 1024u)
#define DW_MAX_FRAME_PIXELS (4u * 1024u * 1024u) /* pixel bytes of one DW_FRAME */

/* Stable error kinds are independent of host GError quark values. */
enum dw_error_kind {
    DW_ERROR_OTHER = 0,
    DW_ERROR_NETWORK,
    DW_ERROR_POLICY,
    DW_ERROR_TLS,
    DW_ERROR_IO,
    DW_ERROR_CANCELLED,
};

enum dw_website_data {
    DW_DATA_MEMORY_CACHE = 1u << 0,
    DW_DATA_DISK_CACHE = 1u << 1,
    DW_DATA_OFFLINE_CACHE = 1u << 2,
    DW_DATA_COOKIES = 1u << 3,
    DW_DATA_SESSION_STORAGE = 1u << 4,
    DW_DATA_LOCAL_STORAGE = 1u << 5,
    DW_DATA_INDEXED_DB = 1u << 6,
    DW_DATA_FETCH_CACHE = 1u << 7,
    DW_DATA_WEBSQL = 1u << 8, /* No WebSQL storage exists in the current engine. */
    DW_DATA_SERVICE_WORKERS = 1u << 9,
    DW_DATA_ALL = (1u << 10) - 1,
};

enum dw_opcode {
    DW_CREATE = 1,       /* version, X11 parent, width, height, persistent (5 u32),
                         * store identifier (u64; persistent=0, ephemeral nonzero).
                         * Parent 0 (Wayland): the page renders offscreen and the
                         * helper sends it as DW_FRAME; the client draws it and
                         * forwards input with the opcodes from 15. */
    DW_LOAD_URI,         /* URI (GET); unsupported request methods need a later opcode */
    DW_LOAD_HTML,        /* base URI byte count (u32), base URI, HTML */
    DW_DECIDE,           /* WebKit action policy (u32): cancel=0, allow=1, download=2,
                         * allow without app link=3; header id is DW_POLICY id. */
    DW_RESIZE,           /* width, height (two u32) */
    DW_CLOSE,            /* empty; disconnect also destroys the view */
    DW_LOAD_REQUEST,     /* URI bytes (u32), header count (u32), URI, then headers:
                         * name bytes (u32), value bytes (u32), name, value.
                         * GET only; engine-originated forms retain POST semantics. */
    DW_CLIENT_EVENT = 8, /* opt-in numeric Cocoa callback diagnostic (one u32). */
    DW_STORE_OPEN = 9,   /* version, persistent (2 u32), store identifier (u64).
                         * A lease connection keeps the store alive; no reply. */
    DW_STORE_CLEAR,      /* store-only connection: type mask (u32), modified-since
                         * Unix microseconds (u64; zero means all dates). */
    DW_APPLICATION_NAME, /* UTF-8 applicationNameForUserAgent, appended to the
                         * engine's default User-Agent; empty restores default. */
    DW_TRANSIENT_FOR,    /* xdg-foreign v2 handle of the client's toplevel (UTF-8,
                         * at most DW_MAX_HANDLE bytes), the parent of portal
                         * dialogs; empty when it has none. */
    DW_POINTER = 15,     /* offscreen view: pointer position in view points (2 i32) */
    DW_BUTTON,           /* Cocoa button number, pressed (2 u32) */
    DW_POINTER_LEFT,     /* empty: the pointer left the view */
    DW_SCROLL,           /* precise (u32), dx, dy (2 i32) in thousandths, Cocoa signs:
                         * points when precise, wheel notches otherwise */
    DW_KEY,              /* macOS virtual key code, pressed (2 u32); no repeats */
    DW_FOCUS,            /* the view is the key window's first responder (u32) */
    DW_DRAWS_BACKGROUND, /* the page draws its default background (u32); 0 leaves
                         * transparent what the page itself does not paint */
    DW_READY = 101,      /* embedded native X11 child (u32; 0 when offscreen) */
    DW_POLICY,           /* navigation type (u32; other=UINT32_MAX), URI byte count,
                         * HTTP method byte count (2 u32), URI, HTTP method.
                         * Bodies remain inside the engine; reply DW_DECIDE. */
    DW_LOAD_CHANGED,     /* WebKitLoadEvent (u32), no URI or document contents */
    DW_LOAD_FAILED,      /* error kind (u32), native code (i32), no message/URI */
    DW_LOAD_PROGRESS,    /* estimated progress in millionths (u32, 0..1000000). */
    DW_RESPONSE_POLICY,  /* flags (main=1, MIME supported=2), HTTP status (u32),
                         * content length (u64; UINT64_MAX unknown), URI bytes,
                         * MIME bytes, header count (3 u32), URI, MIME, then
                         * name/value lengths and bytes as in DW_LOAD_REQUEST.
                         * Reply with DW_DECIDE and the policy identifier. */
    DW_URI_CHANGED,      /* current main-page URI, UTF-8; empty means no URI.
                         * Never record this payload in diagnostics. */
    DW_STORE_CLEARED,    /* outcome (u32): 0=done, 1=failed, 2=unsupported time range.
                         * Header identifier matches DW_STORE_CLEAR. */
    DW_FRAME,            /* offscreen view: canvas width, height, then a patch x, y,
                         * width, height (6 u32) and its premultiplied BGRA rows,
                         * top-down. A new canvas size clears the canvas. */
    DW_CURSOR,           /* offscreen view: pointer shape (u32, enum dw_cursor) */
};

enum dw_cursor {
    DW_CURSOR_ARROW = 0,
    DW_CURSOR_POINTING_HAND,
    DW_CURSOR_IBEAM,
    DW_CURSOR_CROSSHAIR,
    DW_CURSOR_NOT_ALLOWED,
    DW_CURSOR_OPEN_HAND,
    DW_CURSOR_CLOSED_HAND,
    DW_CURSOR_RESIZE_LEFT_RIGHT,
    DW_CURSOR_RESIZE_UP_DOWN,
    DW_CURSOR_HIDDEN,
};

#endif
