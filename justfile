
# Run the user-facing launcher, e.g. `just pomlet open ~/report.docx` or `just pomlet doctor`.
[group('launcher')]
[positional-arguments]
pomlet *args:
    @cargo run --quiet --release --manifest-path src/native/launcher/Cargo.toml -- "$@"

# Build the launcher and native sign-in helpers with Nix.
[group('launcher')]
pomlet-package:
    nix-build packaging/nix -A pomlet

# Pack the launcher and native helpers of a commit, with vendored crates, as the source of the distribution packages.
[group('launcher')]
[script('bash')]
native-source rev="HEAD" output="build/dist":
    set -euo pipefail
    version=$(git show '{{rev}}:src/native/launcher/Cargo.toml' | sed -n 's/^version = "\(.*\)"/\1/p' | head -1)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    tree="$work/pomlet-native-$version"
    mkdir -p "$tree/.cargo" '{{output}}'
    git archive '{{rev}}' src/native/launcher src/native/webview src/native/auth-session src/native/keystore | tar -x --strip-components=2 -C "$tree"
    git show '{{rev}}:LICENSE' > "$tree/keystore/COPYING"
    cargo vendor --locked --versioned-dirs --manifest-path "$tree/launcher/Cargo.toml" --sync "$tree/keystore/Cargo.toml" --sync "$tree/webview/Cargo.toml" "$tree/vendor" \
        | sed "s|$tree/||" > "$tree/.cargo/config.toml"
    archive="$(realpath '{{output}}')/pomlet-native-$version.tar.gz"
    tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(git log -1 --format=%ct '{{rev}}')" -C "$work" -c "pomlet-native-$version" | gzip -n > "$archive"
    sha256sum "$archive"

# Build the Ubuntu 26.04 image (clang 21, which upstream's WebKit port needs) that compiles Darling.
[group('build')]
build-image:
    podman build --build-arg BASE_IMAGE=docker.io/library/ubuntu:26.04 --tag localhost/pomlet-darling-build:latest --file ci/Debian.Dockerfile packaging/debian

# Fetch the Git LFS files of the swift and icu submodules: the prebuilt swift.org runtime and the ICU data.
[group('build')]
lfs-fetch:
    git_dir="$(git rev-parse --path-format=absolute --git-common-dir)"; \
    podman run --rm --userns keep-id -u "$(id -u):$(id -g)" -v "$PWD:$PWD" -v "$git_dir:$git_dir" -w "$PWD" \
        localhost/pomlet-darling-build:latest \
        sh -ec 'for m in src/external/swift src/external/icu; do git -C "$m" lfs pull; done'

# Builds incrementally into the checkout's one `build` directory. Every checkout shares one ccache
# (~/.cache/pomlet-ccache, at most 2 GB), as all mount at the same paths; as in upstream CI, file
# times are ignored so fresh checkouts hit. The profile applies when `build` is first configured:
# release (-O2 -g) or dev (-O1, line tables only: smaller objects and quicker links, backtraces
# still show functions and lines).
[doc('Fetch LFS files, then compile Darling incrementally into ./build inside the build image (hours the first time).')]
[group('build')]
build $jobs=num_cpus() $memory="8g" $profile="release" $image="localhost/pomlet-darling-build:latest": lfs-fetch
    mkdir -p build "$HOME/.cache/pomlet-ccache"
    podman run --rm --network none --cpus "$jobs" --memory "$memory" --userns keep-id -u "$(id -u):$(id -g)" \
        -v "$PWD:/src/mnt" -v "$PWD/build:/build/cmake" -v "$HOME/.cache/pomlet-ccache:/ccache" \
        -e JOBS="$jobs" -e PROFILE="$profile" -e CCACHE_DIR=/ccache -e CCACHE_MAXSIZE=2G -e CCACHE_COMPILERCHECK=content \
        -e CCACHE_SLOPPINESS=time_macros,include_file_mtime,include_file_ctime -w /src/mnt \
        "$image" sh -ec ' \
        case "$PROFILE" in release) flags="-O2 -g";; dev) flags="-O1 -gline-tables-only";; \
            *) echo "unknown profile $PROFILE (release or dev)" >&2; exit 2;; esac; \
        test -f /build/cmake/build.ninja || cmake -G Ninja -S /src/mnt -B /build/cmake -DCOMPONENTS=stock,jsc \
            -DTARGET_i386=OFF -DCMAKE_BUILD_TYPE=RelWithDebInfo -DENABLE_TESTS=OFF -DDARLING_SWIFT_JOBS="$JOBS" \
            -DCMAKE_C_FLAGS_RELWITHDEBINFO="$flags -DNDEBUG" -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="$flags -DNDEBUG" \
            -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
            -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache; \
        cmake --build /build/cmake --parallel "$JOBS"'

# Install a built Darling tree and package it as the runtime image.
[group('build')]
runtime-image build="build" output="build/runtime" tag="localhost/pomlet-runtime:latest":
    rm -rf "{{output}}"
    python3 tools/runtime-image "{{build}}" --output "{{output}}" --tag "{{tag}}"

# Install a built Darling tree with Nix so it runs on the host, for `pomlet setup --host --darling OUTPUT/darling/bin/darling`.
[group('build')]
darling-nix build="build" output="build/runtime-nix":
    rm -rf "{{output}}"
    python3 tools/runtime-image "{{build}}" --output "{{output}}" --install-only
    nix-build packaging/nix -A darling -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" --arg runtimeRoot "$(realpath "{{output}}/root")" -o "{{output}}/darling"

# The layer is a plain store path that no Darling update rebuilds; build/app-layers/NAME keeps it alive.
[doc('Install macOS .pkg files once into an app layer, e.g. `just app-layer ~/Downloads/App.pkg`.')]
[group('build')]
[positional-arguments]
app-layer +packages:
    #!/usr/bin/env bash
    set -euo pipefail
    stored=$(for package in "$@"; do printf '(builtins.storePath %s) ' "$(nix-store --add-fixed sha256 "$package")"; done)
    name=$(basename "$1" .pkg | sed -E 's/^[0-9a-z]{32}-//' | tr -c 'A-Za-z0-9+._?=\n-' '-')
    mkdir -p build/app-layers
    NIXPKGS_ALLOW_UNFREE=1 nix-build packaging/nix -A app-layer -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" \
        --arg runtimeRoot "$(realpath build/runtime-nix/root)" --arg macPackages "[ $stored]" -o build/app-layers/capture
    capture=$(readlink -f build/app-layers/capture)
    layer=$(nix store add-path --name "pomlet-app-$name" "$capture")
    nix-store --add-root "build/app-layers/$name" --realise "$layer" > /dev/null
    rm build/app-layers/capture
    nix store delete "$capture" > /dev/null 2>&1 || true
    echo "$layer"

# Needs darling-nix first. Install the result with `nix profile install ./result`.
[doc('Join the launcher, Darling and app layers into one package, e.g. `just pomlet-bundle result build/app-layers/App`.')]
[group('build')]
[positional-arguments]
pomlet-bundle output *layers:
    #!/usr/bin/env bash
    set -euo pipefail
    output=$1
    shift
    stored=$(for layer in "$@"; do printf '(builtins.storePath %s) ' "$(readlink -f "$layer")"; done)
    nix-build packaging/nix -A pomlet-bundle -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" \
        --arg runtimeRoot "$(realpath build/runtime-nix/root)" --arg appLayers "[ $stored]" -o "$output"

# Package a built Darling tree as a Nix-built runtime image, loaded as localhost/pomlet-runtime:nix.
[group('build')]
runtime-image-nix build="build" output="build/runtime-nix": (darling-nix build output)
    nix-build packaging/nix -A runtime-image -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" --arg runtimeRoot "$(realpath "{{output}}/root")" -o "{{output}}/image"
    podman load -i "{{output}}/image"

# Build the runtime image and print, not run, the commands that publish it to a repository like ghcr.io/owner/pomlet-runtime.
[group('build')]
release version repository build="build": (runtime-image build)
    @echo 'podman push localhost/pomlet-runtime:latest docker://{{repository}}:{{version}} --digestfile {{build}}/runtime.digest'
    @echo 'Then pin RELEASE_IMAGE in src/native/launcher/src/setup.rs to {{repository}}@<digest from {{build}}/runtime.digest>.'

# After an upstream sync of a submodule, list the Pomlet hunks of the old tips that no longer exist (TSV).
[group('build')]
sync-lost-hunks repo upstream +refs:
    python3 tools/find-lost-hunks {{quote(repo)}} {{quote(upstream)}} {{refs}}

# EXECUTABLE is the path inside the prefix, e.g. /Applications/App.app/Contents/MacOS/App.

# Check offline that an executable's load commands and imports resolve in a prefix volume; lists what is missing.
[group('app-dev')]
app-closure volume executable:
    podman unshare python3 tools/macho-closure "$(podman volume inspect -f '{{{{.Mountpoint}}' {{quote(volume)}})" {{quote(executable)}}

# Start the headless sway and Xwayland display that UI tests and agents use; prints its WAYLAND_DISPLAY.
[group('app-dev')]
private-display sway="sway" display=":97":
    @tools/private-display {{quote(sway)}} {{quote(display)}}

# The app-* recipes act on the application named by APP (bundle name or identifier) or by the profile's
# applications.app; the profile is POMLET_TEST_PROFILE or ~/.config/pomlet-dev/app.json.

# Inspect the application's process, workspace and resource limits in one call.
[group('app-dev')]
app-status app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} status

# Launch the application once, or reopen the running instance.
[group('app-dev')]
app-launch app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} launch

# Relay host/private CLIPBOARD; exits with the application. Requires clipferry or xclipglue.
[group('app-dev')]
app-clipboard:
    @python3 tools/app-clipboard

# Initialize/unlock the prefix's private default keychain without exposing its secret.
[group('app-dev')]
app-keychain:
    @python3 tools/app-keychain

# Restart only the identified application process, waiting for it to exit first.
[group('app-dev')]
app-restart app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} restart

# Capture only the application's X11 windows without changing the active workspace.
[group('app-dev')]
app-capture app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} capture

# Write the view tree of each application window, with frames, fonts and control texts.
[group('app-dev')]
app-views app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} views

# Count selected compatibility APIs; interact manually during the trace.
[group('app-dev')]
app-trace seconds="10" app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} trace --seconds {{quote(seconds)}}

# Measure CPU and sample hot stacks without recording arguments or payloads.
[group('app-dev')]
app-profile seconds="6" rate="2" app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} profile --seconds {{quote(seconds)}} --rate {{quote(rate)}}

# Print the local investigation checkpoint and freshly verified runtime state.
[group('app-dev')]
app-handoff app="":
    @python3 tools/app-session {{ if app == "" { "" } else { "--app " + quote(app) } }} handoff

# Build and run a standalone Objective-C AppKit fixture in the configured cohort.
[group('test')]
appkit-test $fixture:
    @python3 tools/run-appkit-test "$fixture"

# Reject TIFF decoding failures without publishing uninitialized pixels.
[group('test')]
tiff-decode-failure-test:
    @python3 tools/run-appkit-test TIFFDecodeFailure

# Keep menu drawing, hit testing and overflow aligned around hidden items.
[group('test')]
menu-hidden-geometry-test:
    @python3 tools/run-appkit-test MenuHiddenGeometry

# Observe direct nib outlet assignments as well as setter connections.
[group('test')]
nib-outlet-observation-test:
    @python3 tools/run-appkit-test NibOutletObservation

# Numeric booleans must compare equally in predicates and collections.
[group('test')]
number-boolean-predicates-test:
    @python3 tools/run-appkit-test NumberBooleanPredicates

# Match native button coordinates without losing text-only/image content.
[group('test')]
button-drawing-orientation-test:
    @python3 tools/run-appkit-test ButtonDrawingOrientation

# Compile a C/Objective-C test with the in-tree SDK and run it in a throwaway runtime container.
[group('test')]
[positional-arguments]
darling-test *args:
    @python3 tools/run-darling-test "$@"

# Build a fixture directly with the configured Darwin toolchain (or native Xcode).
[group('test')]
appkit-build $fixture $output="debbuild/compat":
    @bash tools/build-appkit-fixture "$fixture" "$output"

# Check native streaming HTTP decoding against a local fixture server.
[group('test')]
cfnetwork-content-test:
    @python3 tests/cfnetwork/response-encoding.py

# Check stalled-request errors and a subsequent successful local HTTP request.
[group('test')]
url-session-timeout-test:
    @python3 tools/run-appkit-test URLSessionTimeout

# Failed JSON data parses must return an error to their callers.
[group('test')]
json-failure-test:
    @python3 tools/run-appkit-test JSONFailure

# Deliver each cross-thread request once across nested run-loop modes.
[group('test')]
thread-perform-modes-test:
    @python3 tools/run-appkit-test ThreadPerformModes

# Route immediate and deferred notifications to their queue's selected center.
[group('test')]
notification-queue-destination-test:
    @python3 tools/run-appkit-test NotificationQueueDestination

# Allow observer cancellation and defer re-enqueued idle work to later phases.
[group('test')]
notification-queue-reentrancy-test:
    @python3 tools/run-appkit-test NotificationQueueReentrancy

# Preserve requested modes, cancellation identity, common-mode FIFO and dequeue-all.
[group('test')]
notification-queue-modes-test:
    @python3 tools/run-appkit-test NotificationQueueModes

# Release pending senders on cancellation and queue destruction, including empty modes.
[group('test')]
notification-queue-lifetime-test:
    @python3 tools/run-appkit-test NotificationQueueLifetime


# Update active and disabled kqueue timers using combined change flags.
[group('test')]
kqueue-timer-update-test:
    @python3 tools/run-appkit-test KqueueTimerUpdate

# Verify direct memory-stream buffers and JSON stream consumption.
[group('test')]
memory-input-stream-test:
    @python3 tools/run-appkit-test MemoryInputStream

# Ask trustd for public trust-store metadata without accessing keychain items.
[group('test')]
trust-store-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security TrustStoreAvailability

# Evaluate a generated, untrusted public DER certificate through trustd.
[group('test')]
untrusted-certificate-test $certificate:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security UntrustedCertificate "$certificate"

# Check canonical EC point import/export using Darling's typed private headers.
[group('test')]
corecrypto-point-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECPointImport

# Verify public field remainders and all five curve reciprocal tables.
[group('test')]
corecrypto-field-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECFieldReduction

# Reject invalid scalar candidates and propagate random-generator failures.
[group('test')]
corecrypto-keygen-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECKeyGeneration

# Compare public scalar products with an independent affine integer oracle.
[group('test')]
corecrypto-scalar-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECScalarVectors

# Generate disposable fresh key pairs and compare their ECDH results privately.
[group('test')]
corecrypto-agreement-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECKeyAgreement

# Check web-view hierarchy, configuration copies and archive restoration.
[group('test')]
webkit-coding-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=WebKit WebViewCoding

# Check Darwin extended-attribute names, byte counts and missing-attribute errors.
[group('test')]
extended-attributes-test:
    @python3 tools/run-appkit-test ExtendedAttributes

# Check runtime version boundaries and first use on a minimum-size pthread stack.
[group('test')]
availability-version-test:
    @python3 tools/run-appkit-test AvailabilityVersion

# Preserve the worker stack reset when relinking libsystem_kernel components.
[group('test')]
worker-stack-test:
    @python3 tools/run-appkit-test WorkqueueStack

# Check the combined kernel cohort rather than only the newly rebuilt syscall.
[group('test')]
kernel-compat-test: worker-stack-test extended-attributes-test availability-version-test

# Check byte preservation and measure copies across malloc's VM-copy threshold.
[group('test')]
reallocation-copy-test:
    @python3 tools/run-appkit-test --clang-flag=-O2 ReallocationCopy

# Check raw allocation, failed invocation initialization and queued destruction.
[group('test')]
operation-lifetime-test:
    @python3 tools/run-appkit-test OperationInitializationLifetime

# Inspect missing platform services without requesting rights or reading items.
[group('test')]
security-status:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security SecurityAvailability

# Construct a caller descriptor and a new in-memory ACL without keychain access.
[group('test')]
security-access-objects-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security SecurityAccessObjects

# Exercise only a generated private keychain; preserve login/default preferences.
[group('test')]
private-keychain-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security PrivateKeychainLifecycle

# Diagnose process termination after the initial pthread has exited.
[group('test')]
main-thread-termination-test:
    @python3 tools/run-appkit-test MainThreadTermination

# Missing audit devices must take the caller's unavailable path without blocking.
[group('test')]
audit-session-device-test:
    @python3 tools/run-appkit-test --clang-flag=-lbsm AuditSessionDevice

# Exercise rights-free authorization and an existing deny policy through authd.
[group('test')]
authorization-service-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security AuthorizationService

# Check peer cancellation lifetime and message rights on both queue modes.
[group('test')]
xpc-connection-test:
    @python3 tools/run-appkit-test ConnectionCancelLifetime
    @python3 tools/run-appkit-test ConnectionSendRights
    @python3 tools/run-appkit-test ConnectionSendRights workloop

# Fixtures that exercise code of an installed Microsoft Office (Word) in the configured cohort. They test
# Pomlet against that one application's private classes, not generic behaviour; see docs/app-specific-hacks.md.

# Exercise the installed Word menu resource and its outlet initialization.
[group('office-specific')]
office-menu-nib-test:
    @python3 tools/run-appkit-test OfficeMenuNib

# Exercise the installed Office ribbon engines with visible and hidden views.
[group('office-specific')]
office-ribbon-layout-test:
    @python3 tools/run-appkit-test OfficeRibbonLayout

# Verify owned OAuth POST/302 callbacks, cookies and user-agent through Office/WK.
[group('office-specific')]
word-oauth-test $config $helper $xvfb $output:
    @python3 tests/native/word-oauth.py --config "$config" "$helper" "$xvfb" "$output"

# Exercise the installed Word parser with synthetic and public discovery data.
[group('office-specific')]
office-provider-metadata-test:
    @python3 tools/run-appkit-test OfficeProviderMetadata

# Fetch public discovery metadata through Office's own HTTP wrapper and parser.
[group('office-specific')]
office-provider-request-test:
    @python3 tools/run-appkit-test OfficeProviderRequest

# Construct the installed Office embedded-browser host without starting authentication.
[group('office-specific')]
office-webview-contract-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=WebKit OfficeWebviewContract

# Construct Office caches with an owned group; never invoke credential operations.
[group('office-specific')]
office-cache-construction-test:
    @python3 tools/run-appkit-test OfficeCacheConstruction

# Parse manufactured provider responses through Office's actual token models.
[group('office-specific')]
office-owned-token-response-test:
    @python3 tools/run-appkit-test OfficeOwnedTokenResponse
