# Build and run a standalone Objective-C AppKit fixture in the configured cohort.
appkit-test $fixture:
    @python3 tools/run-appkit-test "$fixture"

# Reject TIFF decoding failures without publishing uninitialized pixels.
tiff-decode-failure-test:
    @python3 tools/run-appkit-test TIFFDecodeFailure

# Keep menu drawing, hit testing and overflow aligned around hidden items.
menu-hidden-geometry-test:
    @python3 tools/run-appkit-test MenuHiddenGeometry

# Observe direct nib outlet assignments as well as setter connections.
nib-outlet-observation-test:
    @python3 tools/run-appkit-test NibOutletObservation

# Exercise the installed Word menu resource and its outlet initialization.
office-menu-nib-test:
    @python3 tools/run-appkit-test OfficeMenuNib

# Numeric booleans must compare equally in predicates and collections.
number-boolean-predicates-test:
    @python3 tools/run-appkit-test NumberBooleanPredicates

# Exercise the installed Office ribbon engines with visible and hidden views.
office-ribbon-layout-test:
    @python3 tools/run-appkit-test OfficeRibbonLayout

# Match native button coordinates without losing text-only/image content.
button-drawing-orientation-test:
    @python3 tools/run-appkit-test ButtonDrawingOrientation

# Build a fixture directly with the configured Darwin toolchain (or native Xcode).
appkit-build $fixture $output="debbuild/compat":
    @bash tools/build-appkit-fixture "$fixture" "$output"

# Run the user-facing launcher, e.g. `just oriel open ~/report.docx` or `just oriel doctor`.
[positional-arguments]
oriel *args:
    @python3 tools/oriel "$@"

# Build the launcher and native sign-in helpers with Nix.
oriel-package:
    nix-build nix -A oriel

# Build the Ubuntu 24.04 image that compiles Darling.
build-image:
    podman build --build-arg BASE_IMAGE=docker.io/library/ubuntu:noble --tag localhost/oriel-darling-build:latest --file ci/Debian.Dockerfile debian

# Fetch the Git LFS files of the swift and icu submodules: the prebuilt swift.org runtime and the ICU data.
lfs-fetch:
    podman run --rm --userns keep-id -u "$(id -u):$(id -g)" -v "$PWD:/src/mnt" -w /src/mnt localhost/oriel-darling-build:latest \
        sh -ec 'for m in src/external/swift src/external/icu; do git -C "$m" lfs install --local; git -C "$m" lfs pull; done'

# Configure once, then build Darling incrementally (ccache in DIR/.ccache) in the build image.
build $dir="build" $jobs=num_cpus() $memory="8g": lfs-fetch
    mkdir -p "$dir"
    podman run --rm --network none --cpus "$jobs" --memory "$memory" --userns keep-id -u "$(id -u):$(id -g)" \
        -v "$PWD:/src/mnt" -v "$(realpath "$dir"):/build/cmake" -e JOBS="$jobs" -e CCACHE_DIR=/build/cmake/.ccache -w /src/mnt \
        localhost/oriel-darling-build:latest sh -ec ' \
        test -f /build/cmake/CMakeCache.txt || cmake -S /src/mnt -B /build/cmake -DCOMPONENTS=stock \
            -DTARGET_i386=OFF -DCMAKE_BUILD_TYPE=RelWithDebInfo -DSWIFT_TOOLCHAIN=OFF -DENABLE_TESTS=OFF \
            -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
            -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache; \
        cmake --build /build/cmake --parallel "$JOBS"'

# Install a built Darling tree and package it as the runtime image.
runtime-image build="build" output="build/runtime" tag="localhost/oriel-runtime:latest":
    rm -rf "{{output}}"
    python3 tools/runtime-image "{{build}}" --output "{{output}}" --tag "{{tag}}"

# Inspect the current process, workspace and resource limits in one call.
word-status:
    @python3 tools/word-session status

# Launch the configured current Word once, keeping its windows in oriel.
word-launch:
    @python3 tools/word-session launch

# Relay host/private CLIPBOARD; exits with Word. Requires clipferry or xclipglue.
word-clipboard:
    @python3 tools/word-clipboard

# Initialize/unlock Word's private default keychain without exposing its secret.
word-keychain:
    @python3 tools/word-keychain

# Restart only the identified Word process, waiting for it to exit first.
word-restart:
    @python3 tools/word-session restart

# Capture only Word's X11 windows without changing the active workspace.
word-capture:
    @python3 tools/word-session capture

# Count selected compatibility APIs; interact manually during the trace.
word-trace $seconds="10":
    @python3 tools/word-session trace --seconds "$seconds"

# Observe numeric activation failures without keyboard or rendering counters.
word-licensing-trace $seconds="60":
    @python3 tools/word-session trace --seconds "$seconds" --licensing

# Measure CPU and sample hot stacks without recording arguments or payloads.
word-profile $seconds="6":
    @python3 tools/word-session profile --seconds "$seconds"

# Print the concise investigation handoff and freshly verified runtime state.
word-handoff:
    @python3 tools/word-session handoff

# Verify owned OAuth POST/302 callbacks, cookies and user-agent through Office/WK.
word-oauth-test $config $helper $xvfb $output:
    @python3 tests/native/word-oauth.py --config "$config" "$helper" "$xvfb" "$output"

# Check native streaming HTTP decoding against a local fixture server.
cfnetwork-content-test:
    @python3 tests/cfnetwork/response-encoding.py

# Check stalled-request errors and a subsequent successful local HTTP request.
url-session-timeout-test:
    @python3 tools/run-appkit-test URLSessionTimeout

# Failed JSON data parses must return an error to their callers.
json-failure-test:
    @python3 tools/run-appkit-test JSONFailure

# Deliver each cross-thread request once across nested run-loop modes.
thread-perform-modes-test:
    @python3 tools/run-appkit-test ThreadPerformModes

# Route immediate and deferred notifications to their queue's selected center.
notification-queue-destination-test:
    @python3 tools/run-appkit-test NotificationQueueDestination

# Allow observer cancellation and defer re-enqueued idle work to later phases.
notification-queue-reentrancy-test:
    @python3 tools/run-appkit-test NotificationQueueReentrancy

# Preserve requested modes, cancellation identity, common-mode FIFO and dequeue-all.
notification-queue-modes-test:
    @python3 tools/run-appkit-test NotificationQueueModes

# Release pending senders on cancellation and queue destruction, including empty modes.
notification-queue-lifetime-test:
    @python3 tools/run-appkit-test NotificationQueueLifetime

# Reuse static UTType fallback metadata while observing live registry changes.
uttype-parent-lookup-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/frameworks/UniformTypeIdentifiersRuntime/include --clang-flag=-framework --clang-flag=CoreServices --clang-flag=-framework --clang-flag=UniformTypeIdentifiers UTTypeParentLookup

# Update active and disabled kqueue timers using combined change flags.
kqueue-timer-update-test:
    @python3 tools/run-appkit-test KqueueTimerUpdate

# Verify direct memory-stream buffers and JSON stream consumption.
memory-input-stream-test:
    @python3 tools/run-appkit-test MemoryInputStream

# Ask trustd for public trust-store metadata without accessing keychain items.
trust-store-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security TrustStoreAvailability

# Evaluate a generated, untrusted public DER certificate through trustd.
untrusted-certificate-test $certificate:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security UntrustedCertificate "$certificate"

# Exercise the installed Word parser with synthetic and public discovery data.
office-provider-metadata-test:
    @python3 tools/run-appkit-test OfficeProviderMetadata

# Fetch public discovery metadata through Office's own HTTP wrapper and parser.
office-provider-request-test:
    @python3 tools/run-appkit-test OfficeProviderRequest

# Check canonical EC point import/export using Darling's typed private headers.
corecrypto-point-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECPointImport

# Verify public field remainders and all five curve reciprocal tables.
corecrypto-field-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECFieldReduction

# Reject invalid scalar candidates and propagate random-generator failures.
corecrypto-keygen-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECKeyGeneration

# Compare public scalar products with an independent affine integer oracle.
corecrypto-scalar-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECScalarVectors

# Generate disposable fresh key pairs and compare their ECDH results privately.
corecrypto-agreement-test:
    @python3 tools/run-appkit-test --clang-flag=-I/src/mnt/src/external/corecrypto/include --clang-flag=-Wl,-undefined,dynamic_lookup ECKeyAgreement

# Check web-view hierarchy, configuration copies and archive restoration.
webkit-coding-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=WebKit WebViewCoding

# Construct the installed Office embedded-browser host without starting authentication.
office-webview-contract-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=WebKit OfficeWebviewContract

# Check Darwin extended-attribute names, byte counts and missing-attribute errors.
extended-attributes-test:
    @python3 tools/run-appkit-test ExtendedAttributes

# Check runtime version boundaries and first use on a minimum-size pthread stack.
availability-version-test:
    @python3 tools/run-appkit-test AvailabilityVersion

# Preserve the worker stack reset when relinking libsystem_kernel components.
worker-stack-test:
    @python3 tools/run-appkit-test WorkqueueStack

# Check the combined kernel cohort rather than only the newly rebuilt syscall.
kernel-compat-test: worker-stack-test extended-attributes-test availability-version-test

# Check byte preservation and measure copies across malloc's VM-copy threshold.
reallocation-copy-test:
    @python3 tools/run-appkit-test --clang-flag=-O2 ReallocationCopy

# Check raw allocation, failed invocation initialization and queued destruction.
operation-lifetime-test:
    @python3 tools/run-appkit-test OperationInitializationLifetime

# Inspect missing platform services without requesting rights or reading items.
security-status:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security SecurityAvailability

# Construct a caller descriptor and a new in-memory ACL without keychain access.
security-access-objects-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security SecurityAccessObjects

# Construct Office caches with an owned group; never invoke credential operations.
office-cache-construction-test:
    @python3 tools/run-appkit-test OfficeCacheConstruction

# Parse manufactured provider responses through Office's actual token models.
office-owned-token-response-test:
    @python3 tools/run-appkit-test OfficeOwnedTokenResponse

# Exercise only a generated private keychain; preserve login/default preferences.
private-keychain-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security PrivateKeychainLifecycle

# Diagnose process termination after the initial pthread has exited.
main-thread-termination-test:
    @python3 tools/run-appkit-test MainThreadTermination

# Missing audit devices must take the caller's unavailable path without blocking.
audit-session-device-test:
    @python3 tools/run-appkit-test --clang-flag=-lbsm AuditSessionDevice

# Exercise rights-free authorization and an existing deny policy through authd.
authorization-service-test:
    @python3 tools/run-appkit-test --clang-flag=-framework --clang-flag=Security AuthorizationService

# Check peer cancellation lifetime and message rights on both queue modes.
xpc-connection-test:
    @python3 tools/run-appkit-test ConnectionCancelLifetime
    @python3 tools/run-appkit-test ConnectionSendRights
    @python3 tools/run-appkit-test ConnectionSendRights workloop
