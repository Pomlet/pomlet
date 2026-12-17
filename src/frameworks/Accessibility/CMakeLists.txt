project(AccessibilityFramework)

# Accessibility.framework with the macOS 26 SDK's Swift notification and attributed-string API and its
# settings queries. libAccessibility (src/libaccessibility) is a different library. It replaces the AppIntents
# stand-in when Swift is built.
if (SWIFT_TOOLCHAIN_FOUND)
	set(DARLING_SWIFT_STDLIB_MODULES "${CMAKE_SOURCE_DIR}/src/external/swift/stdlib-modules")
	set(DARLING_SWIFT_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/src/external/swift")
	add_darling_swift_library(Accessibility
		FRAMEWORK
		SOURCES src/Accessibility.swift src/AXChartDescriptor.swift
		NATIVE_SOURCES src/AccessibilitySettings.c src/AXChartDescriptor.m
		NATIVE_FLAGS -fobjc-arc
		MODULES Foundation CoreGraphics Dispatch CoreFoundation ObjectiveC Darwin
		WEAK_MODULES Combine
		FLAGS -Xcc -fmodule-map-file=${CMAKE_SOURCE_DIR}/src/external/swift/overlays/shims/overlay-shims.modulemap
			-Xcc -fmodule-map-file=${CMAKE_CURRENT_SOURCE_DIR}/shims/module.modulemap
		LIBRARIES Foundation)
endif()
