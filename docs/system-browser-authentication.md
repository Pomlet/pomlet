# System-browser authentication

Oriel's ASWebAuthenticationSession implementation delegates an authentication
session to the desktop's default browser. That browser handles WebAuthn with
its installed providers and authenticators. Oriel does not select a password
manager or import vault data. This route uses the stable OpenURI portal, not
the experimental Credential portal adapter used by the embedded WebKit helper.

The Cocoa session uses a private Unix socket selected by
DARLING_AUTH_SESSION_SOCKET. tools/auth-session-broker starts the native helper
inside the caller's resource budget. The helper owns org.oriel.Authentication;
the desktop's D-Bus-activated URI handler delivers callbacks to it without URL
arguments. The application SDK validates OAuth state/PKCE and the response.

Desktop registration is required before a session starts. The source package
under src/native/auth-session includes desktop/service templates and a small
Nix flake. Installing it and selecting callback MIME handlers require separate
review. The user requires lockstep for every system configuration edit. No
system configuration has been changed by the implementation or owned tests.

The current implementation accepts HTTPS initial URLs and a custom callback
scheme. Persistent browser sessions, weak presentation providers, one-shot
accepted starts and main-runloop completion are supported. Unsupported
ephemeral sessions and synchronous preflight failures return NO. Programmatic
cancel/deallocation disconnect without completion. The browser owns its tab;
Oriel does not close or move browser windows. Modern HTTPS callback descriptors
and additional initial headers are not implemented.

## Verification

The installed Word16.113.4 factory MSAIMSIDSystemWebViewControllerFactory returns
AuthenticationSession1 for Default0, and preserves explicit WKWebView2. This
proves a system-browser route exists in the installed library. The request type
used by Word's actual sign-in UI remains unverified; an explicitly requested
embedded view is not rewritten.

The native broker's private-bus tests cover launch/response handling, actual GIO
desktop callback dispatch, callback scheme matching, one active session,
cancellation/disconnect, malformed-client isolation, unsupported ephemeral mode,
registration checks, missing/denying portals, inert activation and parent death.
The SDK fixture passes properties/weak context, unavailable broker, end-to-end
callback through the native broker, cancel, release, wrong callback, oversized
reply and disconnect. The unchanged framework relink matches the installed
baseline byte for byte; only the session object and its direct CoreFoundation
dependency change in the candidate. Both architectures build; x86_64 is exercised.

Evidence and cached build scripts: /tmp/oriel-generic-auth1109 and
/tmp/oriel-auth-session1109. Builds use one CPU/two GiB; combined native/SDK
runtime checks share the existing one CPU/four GiB runtime. Tests use a private
display, private bus, temporary MIME files and manufactured URLs. They do not
authenticate to Microsoft or prove activation, editing or saving.
