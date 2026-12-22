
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

# Build and run fixture suites or single fixtures (tests/appkit/suites.toml); `--with NEED` adds skipped ones.
[group('test')]
[positional-arguments]
test *args:
    @python3 tools/run-appkit-suite "$@"

# Build and run one AppKit fixture with its own arguments.
[group('test')]
[positional-arguments]
appkit-test fixture *args:
    @python3 tools/run-appkit-test "$@"

# Build the offline fixture toolchain (clang, ld64.lld, macOS SDK) and print the profile's build section for it.
[group('test')]
fixture-toolchain:
    #!/usr/bin/env bash
    set -euo pipefail
    toolchain=$(nix-build -o build/fixture-toolchain -E "(import $(nix eval --raw --inputs-from . nixpkgs#path) {}).callPackage ./packaging/nix/fixture-toolchain.nix {}")
    printf '{"build": {"environment": {"POMLET_SWIFT_CLANG": "%s/bin/clang", "POMLET_DARWIN_SDK": "%s/sdk", "POMLET_DARWIN_LINKER": "%s/bin/ld64.lld"}, "clang_flags": ["-idirafter", "%s/x11-include"]}}\n' "$toolchain" "$toolchain" "$toolchain" "$toolchain"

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

# Fixtures that exercise code of an installed Microsoft Office (Word) run with `just test office --with office`. They
# test Pomlet against that one application's private classes, not generic behaviour; see docs/app-specific-hacks.md.

# Verify owned OAuth POST/302 callbacks, cookies and user-agent through Office/WK.
[group('office-specific')]
word-oauth-test $config $helper $xvfb $output:
    @python3 tests/native/word-oauth.py --config "$config" "$helper" "$xvfb" "$output"

# Render website/trailer into website/trailer/trailer.mp4 from the screen recordings in its assets/ (not tracked).
[group('website')]
[script('bash')]
landing-trailer:
    set -euo pipefail
    cd website/trailer
    nix shell nixpkgs#ffmpeg-headless nixpkgs#nodejs_22 nixpkgs#chromium --command bash -c 'python3 -I build.py && PUPPETEER_EXECUTABLE_PATH=$(command -v chromium) HYPERFRAMES_TELEMETRY_DISABLED=1 HYPERFRAMES_SKIP_SKILLS=1 npx --yes hyperframes@0.10.10 render -o trailer.mp4'

# Encode the rendered trailer and its clips from a trailer project directory into the landing page's media.
[group('website')]
landing-media trailer="website/trailer":
    nix shell nixpkgs#ffmpeg-headless --command website/landing/media.sh '{{trailer}}' website/landing/media

# Render the landing page in every language into OUTPUT.
[group('website')]
landing output="build/landing":
    python3 -I website/landing/build.py '{{output}}'

# Render the landing page and serve it on http://pomlet-landing.localhost:PORT.
[group('website')]
landing-serve port="3071": landing
    python3 -m http.server --bind 127.0.0.1 --directory build/landing '{{port}}'
