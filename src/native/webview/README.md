# Native WebKit transport

This Linux helper reuses WebKitGTK 6.0 outside the Mach-O process. `WKWebView`
connects to the host launcher through a private Unix socket. The `pomlet` launcher passes its listener as descriptor 3 to one native host; that host
accepts view and data-store lease connections. `protocol.h` defines
version-12 bounded big-endian frames; never log their contents or put navigation data on
command lines.

The helper embeds its GTK surface in a Cocoa X11 child, loads HTML and GET
requests with headers, resizes, and reports policy/load events. It reparents the
surface before mapping and restores its parent-relative origin on GTK layout;
otherwise an Xwayland WM can take ownership or GTK can move it by root offsets.
Browser pointer/touch presses claim X11 keyboard focus on the embedded child;
DOM focus alone does not select the X11 keyboard recipient. The capture
controller preserves normal WebKit event handling. RevertToParent returns focus
to the Cocoa parent when the child closes.
GTK's X11 APIs have been deprecated since 4.18; this backend remains isolated in
`create_view` and `anchor_surface`.

A Wayland client cannot embed another client's surface, so
on Wayland `DW_CREATE` with parent 0 renders the page offscreen. The helper runs
a private shm-only Wayland compositor (`src/stage.rs`, smithay) and opens it as
a second GDK display; nothing reaches the desktop. It sends damaged areas of
each view, popups included, as `DW_FRAME` patches and pointer shapes as
`DW_CURSOR`; `WKWebView` draws them and forwards pointer, wheel, key and focus
input (`DW_POINTER` to `DW_FOCUS`). Keys travel as macOS key codes and are
translated with the desktop's XKB keymap. `DW_TRANSIENT_FOR` passes the Cocoa
toplevel's xdg-foreign v2 handle as the passkey portal's parent.

Limits: no input methods, scale 1 (blurry on HiDPI), popups are clipped to the
view, the page clipboard stays inside the helper, and Command does not act as
Control. GTK renders the stage with cairo, and WebKit hands it shared memory
frames (`WEBKIT_DMABUF_RENDERER_FORCE_SHM`): cairo would map DMA-BUF frames on
the CPU, which shows black pages on drivers without coherent mappings, such as
virtio-gpu with virgl.

Closing a view destroys and finalizes its GTK window under an X11 error trap,
then synchronizes the display before releasing it. Cocoa can remove the foreign
parent before the helper processes closure; the final window release can still
flush X requests. This cleanup must not abort the shared host or its other views.

The configuration's `applicationNameForUserAgent` is applied before the first
load. It appends the supplied application name to WebKitGTK's default User-Agent;
an empty name restores that default. Neither the name nor the header is logged.

Navigation actions and responses wait for asynchronous Cocoa decisions. Action
requests preserve the engine's HTTP method, including engine-originated form POSTs;
request bodies stay inside WebKitGTK. Native URI changes update WKWebView.URL
and send its KVO notifications, including redirects and script navigation.
Navigation identifiers prevent old explicit loads from replacing newer URL state.
Response metadata preserves URL, status, MIME support, main-frame identity and
HTTP headers in WKNavigationResponse; payloads remain private to the socket. Cancel, allow and WebKit's
allow-without-app-link value retain their meanings; unanswered requests are
denied after 30 seconds. Download policy is currently cancelled. Disconnect
tears down the view and outstanding decisions. The Cocoa bridge uses weak
delegates and socket callbacks in common run-loop modes, without idle polling.

The launcher creates a socket directory owned by the caller with mode 0700 and
accepts only that user's connections. Start it inside the application runtime cgroup so
its children share the aggregate budget. Create its socket after Darling startup
or outside `/var/run` and `/var/tmp`: Darling clears those directories on boot.
The bridge is opt-in through `DARLING_WEBVIEW_SOCKET`; it is selected by the current profile. Hosted account sign-in forms render;
successful sign-in still requires user verification.

The WebKit sandbox and certificate checks remain enabled. The broker checks TLS
availability before advertising readiness. On systems with separate GLib module
outputs, `--gio-modules` supplies their directory using `GIO_EXTRA_MODULES`.
Use the module built for the selected GLib/GnuTLS libraries. The helper's
`--check-runtime` reports TLS availability without creating a UI or networking.

## Passkeys through the desktop Credential portal

The helper includes a WebKit web-process extension and a WebAuthn facade for
engines without a native PublicKeyCredential implementation. Package the sibling
`web-process-extensions` directory with the helper. The extension installs only
in a secure HTTPS main document, before page scripts; it checks the engine's
serialized origin, native frame URI and document generation. Subframes, HTTP,
opaque origins, related-origin requests and conditional mediation are unsupported.

Requests use `org.freedesktop.portal.experimental.Credential` on the desktop
session bus. The portal must have a compatible credential provider; installing
an ordinary desktop portal package alone does not supply one. This experimental
API is documented at
https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.experimental.Credential.html.
No provider is installed or desktop configuration changed by building Pomlet.
When a private D-Bus session wraps the host, pass its desktop bus address via
`--credential-bus-address`; this sets `POMLET_WEBVIEW_CREDENTIAL_BUS_ADDRESS` for
the helper's portal client without moving WebKit onto the desktop bus.

The host checks the current HTTPS origin and validates the relying-party ID
against that host and the public-suffix list. Before portal access it verifies
that the requesting browser document is still current. One ceremony and one
coalesced capability query may run per view. Abort, navigation, renderer death
and view closure cancel work and close submitted portal requests. Missing
providers report unavailable capabilities and reject ceremonies with
NotSupportedError. Requests, assertions, credential IDs and errors are never
logged. The portal/provider performs the actual authenticator operation;
Pomlet forwards the result to the same document.

The `native-webview-passkeys` test runs the actual extension and renderer on a
private display/bus with a manufactured portal. It checks binary request/result
conversion, create/get, origin/RP boundaries, cancellation and missing providers.
This proves bridge behavior, not real authenticator or provider sign-in success.

`DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE` optionally records at most 64 ordinary and 24 rendering numeric
status records per client into a private file. It never records strings from
requests, errors or pages. Event 5 is certificate flags, 6 is process termination,
7 is a policy decision, 8 is a load stage, 10 is HTML byte count and 11 is GET
header count. Events 14/15/16 give requested creation, resize and allocated
widget dimensions (domain=width, code=height). For load errors, domain 1 is WebKit network, 2 is WebKit policy,
3 is GIO TLS, 4 is GIO I/O, 5 is normalized cancellation, and 0 is another
category. Protocol v6 includes this kind alongside the signed native error code.
Cocoa maps cancellation to NSURLErrorDomain/NSURLErrorCancelled; other native
errors preserve their code and kind. The current interactive profile selects a
matching v8 host/framework, including native click focus and Cocoa reattachment.

The host requires --data-directory, private and owned by the caller, and
locks it against concurrent hosts. Each store identity shares one network session;
lease connections preserve ephemeral sessions between views. Default persistent
storage uses private data/cache directories and an SQLite cookie database.
Cocoa renews a lease after detecting host disconnect. Cocoa-initiated non-GET bodies and
popups remain incomplete. On the X11 backend, Cocoa detachment parks the native
subwindow unmapped and reparents it on attachment, preserving the engine,
JavaScript state and pending policies across window changes. Once created, the
engine accepts new loads while detached; reattachment preserves the loaded page.
Initial loads use a child created under a never-ordered temporary window, then
parked before the parent is released. Backends without parking defer initial
loads until attachment. The matching
AppKit/X11 backend must provide CGSubWindow's internal moveToWindow:frame: API;
unsupported backends retain the disconnect behavior.
WKWebView also follows AppKit's effective hide/show callbacks so hiding an
ancestor unmaps the native surface and showing it restores the existing page.
The Cocoa implementation stages a load until window attachment; offscreen
navigation still needs verification. Loading/progress properties send KVO updates
from the native engine's progress and lifecycle callbacks.

Additional numeric diagnostic events: 17 gives the owned X11 child, 18 gives
script start/error/rejection/load categories (0/1/2/3), 19 gives response status
and MIME category (HTML=1, JSON=2, other=0), 20 gives request scheme category
(HTTP=1, HTTPS=2, about=3, file=4, data=5, other=0), 21 gives resource-error
category/code, and 22 gives resource status/MIME (JavaScript=3, CSS=4). Event 23
reports Cocoa callback categories (bit 64 means a live navigation delegate; bit 32
means finish-callback support; values 128..131 report diagnostic flags). No resource URL or error text is logged.
DARLING_WEBVIEW_DIAGNOSTICS enables Cocoa callback reports; an optional private
DARLING_WEBVIEW_SELECTOR_LOG records only method/property identifiers.

Website-data removal uses a store-only connection, without creating a browser.
DW_STORE_CLEAR carries a type mask and modified-since Unix microseconds (zero
means all dates); DW_STORE_CLEARED returns success, failure or unsupported range.
The existing framed Cocoa transport delivers one asynchronous completion in main
common run-loop modes. The host maps each stable category explicitly to GTK and
cancels pending work on disconnect. WebSQL has no storage in this engine.
GTK cannot delete cookies over a time range: persistent date-limited cookie
requests return unsupported and preserve cookies. A fully covered new ephemeral
store can be cleared in full. Future dates are no-ops. The public Cocoa API has
no error parameter; terminal failures still invoke completion and emit only a
numeric generic failure status.

Event 29 gives the visible email control center as numeric x/y coordinates.
It shares the bounded render budget and reads no field values. Owned tests verify
the target against a known email input before private synthetic input is sent.

Rendering event 24 contains white sample count out of 1024, without saving pixels.
Event 25 contains body/child/display/visibility flags (bits 0..3), visible email,
password and form flags (bits 4..6), viewport, document visibility and focus flags
(bits 7..9). Event 26 indicates snapshot failure or an oversized surface; snapshots
are limited to two million pixels. With numeric diagnostics enabled, SIGUSR2
requests these counters on demand; SIGWINCH queues redraw only. SIGUSR1 belongs
to JavaScriptCore. Event 27 gives requested cleanup mask and date scope (0=all,
1=bounded); event 28 gives cleanup success/failure. Selector logging reserves
separate bounded budgets for routine methods and actual forwarding stubs; it
never logs arguments. Owned tests cover repaint/navigation/hidden-parent scenes,
cleanup acknowledgements, cookie isolation, cancellation and closed-store reuse.

The helper and its web-process extension are a Cargo workspace (Rust 2024)
built offline against WebKitGTK 6.0 (2.48 or newer), X11 and Wayland. The CMake project
wraps that build and adds the tests; the passkey bridge fixture additionally
needs JSON-GLib, glib-compile-resources and a C compiler. Tests also need
Python 3, Xvfb, libXtst, dbus-run-session and OpenSSL. Run tests inside a cgroup with
at most one CPU and `memory.max <= 2147483648`, with the TLS module
configured. Setting CMake's `WESTON` executable adds the compositor test.

Tests exercise store sharing/isolation, lease lifetime, persistent restart,
malformed-client isolation, real pixels and JavaScript, fragmented frames, HTTP headers,
redirect cancellation without server hits, resize, malformed frames, rejected
header injection, untrusted TLS and disconnect with a pending policy. They verify
the content process's seccomp and user/mount/PID namespaces. Weston additionally
checks the actual compositor screenshot and child origin, rather than just its
backing pixmap. The Xvfb test also uses XTest to click a local input, verifies
DOM focus and the actual X11 keyboard recipient, types a known fixture character and checks a rendered DOM input-event
marker. The runner marks its owned display; input injection refuses an unmarked
or host :0 display. Passing input results are saved as input-result.json.
Headless Weston retains scene/rendering coverage: this installed Xwayland reports
EI setup failure and does not move its synthetic pointer, so that test does not
claim keyboard/pointer coverage. Input into a real application remains a separate workflow.
Disposable TLS keys stay in temporary files. Public HTTPS can be
checked explicitly with `POMLET_WEBVIEW_PUBLIC_TLS=1`; the default tests use only
local servers. The Cocoa fixture additionally checks asynchronous response allow/cancel,
duplicate replies and response metadata. It also closes the original Cocoa
window, waits detached, reparents the loaded view to a new window and verifies
remembered JavaScript state without another load, plus visible marker pixels on
both windows. These fixtures do not exercise Microsoft
account activation.
