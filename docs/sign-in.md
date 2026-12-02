# Sign-in

macOS apps show sign-in pages either in an embedded web view or in
the system browser. Pomlet has a native helper for each, and `pomlet open` starts
both with every launch; the Nix package ships them in `libexec/pomlet`. You
enter credentials in the page; Pomlet does not read or log them.

## Embedded web view

`WKWebView` pages render in `darling-native-webview` (`src/native/webview`), a
WebKitGTK process on the host. On Wayland it renders offscreen and the app's
window draws the page, so no second window appears. Passkeys in this view need
the experimental Credential portal, which most desktops lack.

Word 16.113 signs in this way.

## System browser

`ASWebAuthenticationSession` opens the page in the default browser through the
OpenURI portal, so the browser's password managers and passkeys work. The
broker `pomlet-auth-session` (`src/native/auth-session`) owns the D-Bus name
`org.pomlet.Authentication`; the app reaches it through the socket in
`DARLING_AUTH_SESSION_SOCKET`. The browser's redirect to the app's callback
scheme returns through the desktop entry `org.pomlet.Authentication.desktop`,
which D-Bus-activates the broker without URL arguments. The app checks state,
PKCE and the response itself.

A session starts only when the default handler of the callback scheme is that
entry; otherwise the start fails. Nothing registers app schemes yet: apps pass
the scheme at runtime instead of declaring it in Info.plist, and no Office app
has been seen using this route, so the packages install no entry.

Supported: HTTPS start URLs, custom callback schemes, persistent browser
sessions, one session at a time, cancel and release. Ephemeral sessions are
refused; HTTPS callbacks and extra start headers are not implemented. The
browser keeps its tab.

## Keeping the sign-in

Word keeps its tokens in the keychain. `pomlet setup` creates a managed
keychain, and `pomlet open` starts `pomlet-keystore` (`src/native/keystore`),
which holds the keychain's class keys in the Secret Service
(`org.darlinghq.Pomlet.Keybag`) or, without one, in a 0600 file under
`~/.local/state/pomlet/keystore`. Without the helper, apps lose their sign-in.

## Tests

`src/native/auth-session` tests the broker on a private D-Bus with a fake
OpenURI service and temporary MIME files: callback dispatch, scheme matching,
registration checks, one active session, cancel, malformed clients, missing
portals and parent death. The AuthenticationServices fixture covers the Cocoa
side through the broker. Neither signs in to a real provider.
