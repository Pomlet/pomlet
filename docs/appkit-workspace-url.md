# NSWorkspace URL routing

MacWorkspace.openURL rejects nil or schemeless URLs, delegates valid URLs once
to LSOpenCFURLRef, and returns whether its OSStatus is noErr. It no longer calls
the unimplemented-method exception path.

Local application bundle URLs have real execution coverage through the
LaunchServices backend. Ordinary files and unsupported schemes currently return
NO. HTTP/HTTPS still need a real host opener: the runtime exposes no host D-Bus
portal/opener bridge, and the unused xdg-open constant resolves inside the
container. No host access or default association changes are added.

`tests/appkit/WorkspaceOpenURL.m` is compiled against the native SDK. Darling passed actual
background application execution, owned LaunchServices output URL, nil/relative
URL rejection, non-app/missing/failed-exec cases, unsupported web rejection, and
inherited/supplied UTF-8 environment and argv checks. The native Mac SSH session
returned -10810 for the local app launch; native success is not claimed.

Tests use only disposable background bundles and marker files under the owned
test directory. They do not open a browser or register handlers. Frameworks under
test are selected only for the probe through DYLD_FRAMEWORK_PATH.

The fixture uses checked unlink before each execution check to prevent stale
markers from satisfying the real-launch gate.
