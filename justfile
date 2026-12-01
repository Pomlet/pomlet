
# Run the user-facing launcher, e.g. `just oriel open ~/report.docx` or `just oriel doctor`.
[group('launcher')]
[positional-arguments]
oriel *args:
    @cargo run --quiet --release -j 4 --manifest-path src/native/launcher/Cargo.toml -- "$@"

# Build the launcher and native sign-in helpers with Nix.
[group('launcher')]
oriel-package:
    nix-build nix -A oriel --cores 4

# Pack the launcher and native helpers of a commit, with vendored crates, as the source of the distribution packages.
[group('launcher')]
[script('bash')]
native-source rev="HEAD" output="build/dist":
    set -euo pipefail
    version=$(git show '{{rev}}:src/native/launcher/Cargo.toml' | sed -n 's/^version = "\(.*\)"/\1/p' | head -1)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    tree="$work/oriel-native-$version"
    mkdir -p "$tree/.cargo" '{{output}}'
    git archive '{{rev}}' src/native/launcher src/native/webview src/native/auth-session src/native/keystore | tar -x --strip-components=2 -C "$tree"
    git show '{{rev}}:LICENSE' > "$tree/keystore/COPYING"
    cargo vendor --locked --versioned-dirs --manifest-path "$tree/launcher/Cargo.toml" --sync "$tree/keystore/Cargo.toml" --sync "$tree/webview/Cargo.toml" "$tree/vendor" \
        | sed "s|$tree/||" > "$tree/.cargo/config.toml"
    archive="$(realpath '{{output}}')/oriel-native-$version.tar.gz"
    tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(git log -1 --format=%ct '{{rev}}')" -C "$work" -c "oriel-native-$version" | gzip -n > "$archive"
    sha256sum "$archive"

# Build the Ubuntu 26.04 image (clang 21, which upstream's WebKit port needs) that compiles Darling.
[group('build')]
build-image:
    podman build --build-arg BASE_IMAGE=docker.io/library/ubuntu:26.04 --tag localhost/oriel-darling-build:latest --file ci/Debian.Dockerfile debian

# Fetch the Git LFS files of the swift and icu submodules: the prebuilt swift.org runtime and the ICU data.
[group('build')]
lfs-fetch:
    git_dir="$(git rev-parse --path-format=absolute --git-common-dir)"; \
    podman run --rm --userns keep-id -u "$(id -u):$(id -g)" -v "$PWD:$PWD" -v "$git_dir:$git_dir" -w "$PWD" \
        localhost/oriel-darling-build:latest \
        sh -ec 'for m in src/external/swift src/external/icu; do git -C "$m" lfs pull; done'

# Configure once (Ninja, as upstream CI), then build Darling incrementally in the build image.
# Builds incrementally into the checkout's one `build` directory. Every checkout shares one ccache
# (~/.cache/oriel-ccache, at most 2 GB), as all mount at the same paths; as in upstream CI, file
# times are ignored so fresh checkouts hit. The profile applies when `build` is first configured:
# release (-O2 -g) or dev (-O1, line tables only: smaller objects and quicker links, backtraces
# still show functions and lines).
[group('build')]
build $jobs=num_cpus() $memory="8g" $profile="release" $image="localhost/oriel-darling-build:latest": lfs-fetch
    mkdir -p build "$HOME/.cache/oriel-ccache"
    podman run --rm --network none --cpus "$jobs" --memory "$memory" --userns keep-id -u "$(id -u):$(id -g)" \
        -v "$PWD:/src/mnt" -v "$PWD/build:/build/cmake" -v "$HOME/.cache/oriel-ccache:/ccache" \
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
runtime-image build="build" output="build/runtime" tag="localhost/oriel-runtime:latest":
    rm -rf "{{output}}"
    python3 tools/runtime-image "{{build}}" --output "{{output}}" --tag "{{tag}}"

# Install a built Darling tree with Nix so it runs on the host, for `oriel setup --host --darling OUTPUT/darling/bin/darling`.
[group('build')]
darling-nix build="build" output="build/runtime-nix":
    rm -rf "{{output}}"
    python3 tools/runtime-image "{{build}}" --output "{{output}}" --install-only
    nix-build nix -A darling -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" --arg runtimeRoot "$(realpath "{{output}}/root")" -o "{{output}}/darling"

# Install macOS packages once and keep what the install wrote as an app layer: a plain store path that no
# Darling update rebuilds, e.g. `just app-layer ~/Office.pkg`. build/app-layers/NAME keeps it alive.
[group('build')]
[positional-arguments]
app-layer +packages:
    #!/usr/bin/env bash
    set -euo pipefail
    stored=$(for package in "$@"; do printf '(builtins.storePath %s) ' "$(nix-store --add-fixed sha256 "$package")"; done)
    name=$(basename "$1" .pkg | sed -E 's/^[0-9a-z]{32}-//' | tr -c 'A-Za-z0-9+._?=\n-' '-')
    mkdir -p build/app-layers
    NIXPKGS_ALLOW_UNFREE=1 nix-build nix -A app-layer -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" \
        --arg runtimeRoot "$(realpath build/runtime-nix/root)" --arg macPackages "[ $stored]" -o build/app-layers/capture
    capture=$(readlink -f build/app-layers/capture)
    layer=$(nix store add-path --name "oriel-app-$name" "$capture")
    nix-store --add-root "build/app-layers/$name" --realise "$layer" > /dev/null
    rm build/app-layers/capture
    nix store delete "$capture" > /dev/null 2>&1 || true
    echo "$layer"

# Build Oriel as one package: the launcher, Darling's components (after darling-nix) and app layers, joined
# in the store, e.g. `just oriel-bundle result build/app-layers/Office`, then `nix profile install ./result`.
[group('build')]
[positional-arguments]
oriel-bundle output *layers:
    #!/usr/bin/env bash
    set -euo pipefail
    output=$1
    shift
    stored=$(for layer in "$@"; do printf '(builtins.storePath %s) ' "$(readlink -f "$layer")"; done)
    nix-build nix -A oriel-bundle --cores 4 -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" \
        --arg runtimeRoot "$(realpath build/runtime-nix/root)" --arg appLayers "[ $stored]" -o "$output"

# Package a built Darling tree as a Nix-built runtime image, loaded as localhost/oriel-runtime:nix.
[group('build')]
runtime-image-nix build="build" output="build/runtime-nix": (darling-nix build output)
    nix-build nix -A runtime-image -I nixpkgs="$(nix eval --raw --inputs-from . nixpkgs#path)" --arg runtimeRoot "$(realpath "{{output}}/root")" -o "{{output}}/image"
    podman load -i "{{output}}/image"

# Build the runtime image and print, not run, the commands that publish it to a repository like ghcr.io/owner/oriel-runtime.
[group('build')]
release version repository build="build": (runtime-image build)
    @echo 'podman push localhost/oriel-runtime:latest docker://{{repository}}:{{version}} --digestfile {{build}}/runtime.digest'
    @echo 'Then pin RELEASE_IMAGE in src/native/launcher/src/setup.rs to {{repository}}@<digest from {{build}}/runtime.digest>.'

# After an upstream sync of a submodule, list the Oriel hunks of the old tips that no longer exist (TSV).
[group('build')]
sync-lost-hunks repo upstream +refs:
    python3 tools/find-lost-hunks {{quote(repo)}} {{quote(upstream)}} {{refs}}

# Check offline that Word's load commands and imports resolve in a prefix volume (exit 1 lists what is missing).
[group('word-dev')]
word-closure volume="oriel-word-merge-prefix" executable="/Applications/Microsoft Word 16.113.4.app/Contents/MacOS/Microsoft Word":
    podman unshare python3 tools/macho-closure "$(podman volume inspect -f '{{{{.Mountpoint}}' '{{volume}}')" '{{executable}}'

# Start the headless private Weston and Xwayland display that UI tests and agents use.
[group('word-dev')]
private-display weston="weston" display=":97":
    @tools/private-display "{{weston}}" "{{display}}"

# Inspect the current process, workspace and resource limits in one call.
[group('word-dev')]
word-status:
    @python3 tools/word-session status

# Launch the configured current Word once, keeping its windows in oriel.
[group('word-dev')]
word-launch:
    @python3 tools/word-session launch

# Relay host/private CLIPBOARD; exits with Word. Requires clipferry or xclipglue.
[group('word-dev')]
word-clipboard:
    @python3 tools/word-clipboard

# Initialize/unlock Word's private default keychain without exposing its secret.
[group('word-dev')]
word-keychain:
    @python3 tools/word-keychain

# Restart only the identified Word process, waiting for it to exit first.
[group('word-dev')]
word-restart:
    @python3 tools/word-session restart

# Capture only Word's X11 windows without changing the active workspace.
[group('word-dev')]
word-capture:
    @python3 tools/word-session capture

# Write the view tree of each Word window, with frames, fonts and control texts.
[group('word-dev')]
word-views:
    @python3 tools/word-session views

# Count selected compatibility APIs; interact manually during the trace.
[group('word-dev')]
word-trace $seconds="10":
    @python3 tools/word-session trace --seconds "$seconds"

# Observe numeric activation failures without keyboard or rendering counters.
[group('word-dev')]
word-licensing-trace $seconds="60":
    @python3 tools/word-session trace --seconds "$seconds" --licensing

# Measure CPU and sample hot stacks without recording arguments or payloads.
[group('word-dev')]
word-profile $seconds="6" $rate="2":
    @python3 tools/word-session profile --seconds "$seconds" --rate "$rate"

# Print the concise investigation handoff and freshly verified runtime state.
[group('word-dev')]
word-handoff:
    @python3 tools/word-session handoff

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

# Exercise the installed Word menu resource and its outlet initialization.
[group('test')]
office-menu-nib-test:
    @python3 tools/run-appkit-test OfficeMenuNib

# Numeric booleans must compare equally in predicates and collections.
[group('test')]
number-boolean-predicates-test:
    @python3 tools/run-appkit-test NumberBooleanPredicates

# Exercise the installed Office ribbon engines with visible and hidden views.
[group('test')]
office-ribbon-layout-test:
    @python3 tools/run-appkit-test OfficeRibbonLayout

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

# Verify owned OAuth POST/302 callbacks, cookies and user-agent through Office/WK.
[group('test')]
word-oauth-test $config $helper $xvfb $output:
    @python3 tests/native/word-oauth.py --config "$config" "$helper" "$xvfb" "$output"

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

# Exercise the installed Word parser with synthetic and public discovery data.
[group('test')]
office-provider-metadata-test:
    @python3 tools/run-appkit-test OfficeProviderMetadata

# Fetch public discovery metadata through Office's own HTTP wrapper and parser.
[group('test')]
office-provider-request-test:
    @python3 tools/run-appkit-test OfficeProviderRequest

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

# Construct the installed Office embedded-browser host without starting authentication.
[group('test')]
office-webview-contract-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=WebKit OfficeWebviewContract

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

# Construct Office caches with an owned group; never invoke credential operations.
[group('test')]
office-cache-construction-test:
    @python3 tools/run-appkit-test OfficeCacheConstruction

# Parse manufactured provider responses through Office's actual token models.
[group('test')]
office-owned-token-response-test:
    @python3 tools/run-appkit-test OfficeOwnedTokenResponse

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
