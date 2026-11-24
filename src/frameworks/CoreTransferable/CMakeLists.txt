project(CoreTransferable)

# CoreTransferable.framework with the macOS 26 SDK's Transferable protocols. It replaces the AppIntents
# stand-in when Swift is built.
if (SWIFT_TOOLCHAIN_FOUND)
	set(DARLING_SWIFT_STDLIB_MODULES "${CMAKE_SOURCE_DIR}/src/external/swift/stdlib-modules")
	set(DARLING_SWIFT_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/src/external/swift")
	add_darling_swift_library(CoreTransferable
		FRAMEWORK
		SOURCES src/CoreTransferable.swift
		MODULES Foundation Dispatch CoreFoundation ObjectiveC Darwin
		WEAK_MODULES Combine
		FLAGS -Xcc -fmodule-map-file=${CMAKE_SOURCE_DIR}/src/external/swift/overlays/shims/overlay-shims.modulemap
		LIBRARIES Foundation)
endif()
