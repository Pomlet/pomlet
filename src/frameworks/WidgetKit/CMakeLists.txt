project(WidgetKit)

# WidgetKit.framework with the macOS 26 SDK's Swift API for apps that query and reload their widgets.
# Darling hosts no widgets, so apps see none configured. It replaces the AppIntents stand-in when Swift is built and
# re-exports AppIntents like the stand-in did, which keeps the widget configuration symbols it defines bindable.
if (SWIFT_TOOLCHAIN_FOUND)
	set(DARLING_SWIFT_STDLIB_MODULES "${CMAKE_SOURCE_DIR}/src/external/swift/stdlib-modules")
	set(DARLING_SWIFT_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/src/external/swift")
	add_darling_swift_library(WidgetKit
		FRAMEWORK
		SOURCES src/WidgetKit.swift
		MODULES Foundation Dispatch CoreFoundation ObjectiveC Darwin
		WEAK_MODULES Combine
		FLAGS -Xcc -fmodule-map-file=${CMAKE_SOURCE_DIR}/src/external/swift/overlays/shims/overlay-shims.modulemap
		LIBRARIES Foundation
		LINK_FLAGS "-Wl,-reexport_library,${CMAKE_BINARY_DIR}/src/frameworks/AppIntents/AppIntents")
	add_dependencies(swiftWidgetKit AppIntents)
endif()
