# Application-specific hacks

Pomlet is meant to be a generic macOS compatibility layer, but so far it has been
driven by one application, Microsoft Word for Mac (Office 16.11x). This file
lists the places that exist only for Office or that implement just as much as
Office needs. Each entry gives the place, what it does and what a generic fix
would be. Comments that cite Word only as evidence for general macOS behaviour
(e.g. "Word fills its menus in -menuWillOpen:") are not hacks and are not
listed.

Add an entry whenever you add a special case for one application; remove it
when the generic fix lands.

## Runtime

| Hack | Where | Generic fix |
| --- | --- | --- |
| Disables Microsoft AutoUpdate's Update Assistant launch agent (`com.microsoft.update.agent`), which polls hourly. | `src/launchd/default-overrides.plist` | Let users disable any launch agent through the launcher or profile instead of shipping a vendor's label. |
| Empty stand-in frameworks (Charts, PhotosUI, _StoreKit_SwiftUI, and without a Swift toolchain Accessibility, CoreTransferable, SwiftUI, WidgetKit) that re-export AppIntents so Word's strong links resolve. | `src/frameworks/AppIntents/CMakeLists.txt`, `stub-libraries.txt` | Implement the frameworks, or generate stubs from SDK export lists for every framework rather than Word's import list. |
| SwiftUI and Swift-overlay symbols defined because Word imports them, including `Log.runtimeIssues`. | `src/frameworks/AppIntents/src/SwiftUICompatibility.c`; `tools/swiftui-aliases` checks a closure for more | A real SwiftUI runtime, or overlay stubs generated from the SDK. |
| Built-in drawings only for the SF Symbols Word's default views use. | `src/frameworks/AppIntents/src/SwiftUI/Image.swift` (`NativeSymbolBuiltins`) | Load a symbol catalog, or draw the whole public symbol set. |
| Swift AppKit overlay symbols needed for recent Office to load. | `src/external/cocotron/AppKit/SwiftCompatibility.m` | Complete the AppKit Swift overlay from the SDK. |
| `-[NSView backgroundColor]`/`setBackgroundColor:`, which Office's Open window sends to a plain layer-backed view; public AppKit documents no such method. | `src/external/cocotron/AppKit/NSView+OfficeBackgroundColor.m` | Black-box check on macOS whether a plain NSView responds to it; then keep it as a `QUIRK:` or remove it. |
| Only the vImage operations Office calls. | `src/frameworks/Accelerate/vImage/src/vImagePixelOperations.c` | Implement vImage by family, tested against the SDK headers. |
| `csrutil` exists because Word launches it with `-[NSTask launch]`. | `src/tools/csrutil.c` | Ship the full set of macOS command-line tools that applications commonly spawn. |
| `WKContentWorld` identity semantics written for Office's comparisons. | `src/frameworks/WebKit/src/WKUserScript.m` | Verify against macOS WebKit; keep if it matches. |

## Tests and tooling

| Hack | Where | Generic fix |
| --- | --- | --- |
| Fixtures that load an installed Office and drive its private classes (sign-in, caches, ribbon, menus, licensing, browser host). | the `office` suite and need in `tests/appkit/suites.toml`; the `office-specific` group in the justfile | Turn each finding into a fixture against public API, as the generic AppKit fixtures do; keep these only as smoke tests. |
| Native tests of Word's OAuth callbacks, pinned signature and Office's TLS configuration, and a darlingserver exec fixture named after the Word failure it reproduced. | `tests/native/word-oauth.py`, `word-pinned-signature.py`, `urlsession-tls.py`, `word-false-exec.c`; `just word-oauth-test` | Test the web-view and keychain helpers against an owned fixture application. |
| Office-specific trace probes (Mso restore APIs, `LicenseService`) were removed from `app-session trace`; pass them with `--symbol` when needed. | `tools/app-session` | None needed. |

## Compatibility with Word-only launchers

| Hack | Where | Generic fix |
| --- | --- | --- |
| Profiles with a `word` section load as `applications`; `~/.config/pomlet/word.json`, `word/keychain` and `pomlet-word.desktop` move to neutral names once. | `src/native/launcher/src/profile.rs`, `paths.rs`, `desktop.rs` | Drop once no installation predates the generic launcher. |
| The default keychain keeps a Word-era file name. | `src/native/keychain.m` | Migrate the keychain list entry, then rename. |
