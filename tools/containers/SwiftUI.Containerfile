FROM localhost/oriel-darling-build:latest AS swift-build
ENV LIBTOOL=/usr/bin/llvm-libtool-darwin-18
COPY --from=darwin-linker /ld64.lld /opt/oriel-toolchain/ld64.lld

COPY --chown=1111:1111 src/frameworks/FoundationAttributed/Package.swift /src/src/frameworks/FoundationAttributed/Package.swift
COPY --chown=1111:1111 src/frameworks/FoundationAttributed/src /src/src/frameworks/FoundationAttributed/src
COPY --chown=1111:1111 src/frameworks/OSLogRuntime/include/OrielOSLog/OrielOSLog.h /src/src/frameworks/OSLogRuntime/include/OrielOSLog/OrielOSLog.h
COPY --chown=1111:1111 src/frameworks/AppIntents/Package.swift /src/src/frameworks/AppIntents/Package.swift
COPY --chown=1111:1111 src/frameworks/AppIntents/SwiftPM /src/src/frameworks/AppIntents/SwiftPM
COPY --chown=1111:1111 src/frameworks/AppIntents/src/SwiftUI /src/src/frameworks/AppIntents/src/SwiftUI
COPY tools/build-swiftui-runtime /src/tools/build-swiftui-runtime
COPY tools/lib/darwin-swift-build /src/tools/lib/darwin-swift-build

ARG ORIEL_SWIFT_CONFIGURATION=debug
ARG ORIEL_SWIFT_CACHE=oriel-swift62-sdk262-debug801
# Change this only to exercise SwiftPM again instead of reusing the image RUN layer.
ARG ORIEL_BUILD_CHECK=first
RUN --mount=type=bind,from=toolchain,target=/toolchain,ro \
    --mount=type=cache,id=${ORIEL_SWIFT_CACHE},target=/cache/providers,uid=1111,gid=1111,sharing=locked \
    test -n "$ORIEL_BUILD_CHECK" && \
    ORIEL_SWIFTC=/toolchain/toolchain/usr/bin/swiftc \
    ORIEL_DARWIN_SDK=/toolchain/MacOSX26.2.sdk \
    ORIEL_SWIFT_RESOURCE_DIR=/toolchain/darwin-resource \
    ORIEL_DARWIN_LINKER=/opt/oriel-toolchain/ld64.lld \
    ORIEL_SWIFT_SCRATCH_PATH=/cache/providers \
    ORIEL_SWIFT_CONFIGURATION="$ORIEL_SWIFT_CONFIGURATION" \
        /src/tools/build-swiftui-runtime /tmp/oriel-build/libOrielSwiftUIRuntime.dylib

FROM scratch AS artifacts
COPY --from=swift-build /tmp/oriel-build/libOrielFoundationAttributed.dylib /oriel-artifacts/
COPY --from=swift-build /tmp/oriel-build/libOrielSwiftUIRuntime.dylib /oriel-artifacts/
