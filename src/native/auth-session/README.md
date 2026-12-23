# System-browser authentication broker

This helper implements the host side of Pomlet's system-browser sessions. It is
independent of the passkey provider: the ordinary browser and its installed
extensions handle authentication. It does not implement an authenticator or
import credentials from a password manager.

The caller passes a connected Unix socket as fd3, or a listening socket with
`--serve`. Clients must have the same UID as the helper. `protocol.h` describes
the bounded framing; a connection carries one session. The helper owns
`org.pomlet.Authentication` on the selected desktop session bus and accepts
callbacks through `org.freedesktop.Application.Open` at
`/org/pomlet/Authentication`.

Pomlet carries URLs over the private socket and D-Bus and keeps them off its own
process arguments and logs. The helper opens HTTPS authentication URLs using
the normal OpenURI portal; the portal/browser controls its external launch
implementation. The helper accepts one active ceremony and matches the callback scheme;
the app's authentication library remains responsible for OAuth state/PKCE and
response validation. Cancellation, disconnect and timeout release the session.
The browser's tab is owned by the browser and is not closed or manipulated.
Before launching, the helper requires the callback scheme's default handler to
be `org.pomlet.Authentication.desktop`, D-Bus activatable, with no Exec field-code
placeholders. An absent or different registration fails without opening a URL.

Ephemeral browser sessions are explicitly unsupported: the default browser
cannot promise an isolated/private session through this interface. Such a start
returns `OA_START_EPHEMERAL_UNSUPPORTED` before launching anything. The helper
does not silently use persistent browsing data instead.

`POMLET_AUTH_BUS_ADDRESS` selects an explicit desktop bus when a private bus wraps
the parent process. Otherwise the normal session bus is used. `--check-runtime`
only checks bus connectivity. `--callback-service` is an inert activation
fallback: it accepts no socket, reports NoSession to Open, and exits after five
seconds. It does not queue for or take over another broker's bus name; when
another broker owns it, it exits with status 3. Other startup failures exit with
status 2.

Any number of brokers, one per Pomlet prefix, run at once. Each queues for the
bus name, and the desktop delivers callbacks to the one that owns it. A callback
that matches none of its sessions goes to the queued brokers in turn, by their
unique bus names, until one takes it. When the owner exits, the bus passes the
name to the next queued broker. A `--serve` broker outlives the process that
started it and stops on SIGTERM.

The package includes desktop and D-Bus service entries using
`DBusActivatable=true` and Exec commands without URI placeholders. MIME
associations remain explicit: an application's callback scheme must resolve to
this handler before authentication can start. The included `pomlet-auth` scheme
is used for the owned integration fixture. Building and testing do not install
the entries, register defaults or change system configuration.

`flake.nix` exports the source package for x86_64-linux and aarch64-linux. A
parent flake can make its nixpkgs input follow the parent's existing pin. The
package includes the private-bus integration checks; it requires only GIO for
the broker and Python/D-Bus tools for those checks.

Build with CMake, pkg-config and GIO's Unix development headers. The integration
test uses a private D-Bus session and a manufactured OpenURI service; it never
opens a real browser or modifies desktop configuration. Run it at one CPU and
at most 2 GiB, with core dumps disabled.
