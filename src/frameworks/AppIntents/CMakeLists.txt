project(AppIntents)

remove_sdk_framework(AppIntents)

set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "300.4.48")
set(FRAMEWORK_VERSION "A")

generate_sdk_framework(AppIntents
	VERSION ${FRAMEWORK_VERSION}
	HEADER "include/AppIntents"
)

add_framework(AppIntents
	FAT
	CURRENT_VERSION
	VERSION ${FRAMEWORK_VERSION}

	SOURCES
		src/AppIntents.c
		src/CompatibilityStub.c
		src/SwiftUICompatibility.c
		src/ChartsCompatibility.c
		src/ModernCompatibility.m

	DEPENDENCIES
		system
		objc
		Foundation
		AppKit
)

# Current applications strongly link these frameworks, which Darling does not implement yet. Each one is an empty
# framework that re-exports AppIntents, which defines the symbols applications import from them (stub-libraries.txt). The
# targets are <name>_stand_in, since libAccessibility already has the target name Accessibility.
set(POMLET_STAND_INS Charts PhotosUI _AppIntents_SwiftUI _StoreKit_SwiftUI)
if (NOT SWIFT_TOOLCHAIN_FOUND)
	list(APPEND POMLET_STAND_INS Accessibility CoreTransferable SwiftUI WidgetKit)
endif()
foreach(stand_in ${POMLET_STAND_INS})
	add_framework(${stand_in}
		FAT
		CURRENT_VERSION
		VERSION ${FRAMEWORK_VERSION}
		TARGET_NAME ${stand_in}_stand_in

		SOURCES
			src/StandIn.c

		LINK_FLAGS
			"-Wl,-reexport_library,${CMAKE_CURRENT_BINARY_DIR}/AppIntents"

		DEPENDENCIES
			system
	)
	add_dependencies(${stand_in}_stand_in AppIntents)
endforeach()

# SwiftUI.framework: Pomlet's SwiftUI over AppKit views (src/SwiftUI), with the public type and metadata
# names apps bind. It needs the Swift toolchain, like the overlays it imports.
if (SWIFT_TOOLCHAIN_FOUND)
	set(DARLING_SWIFT_STDLIB_MODULES "${CMAKE_SOURCE_DIR}/src/external/swift/stdlib-modules")
	set(DARLING_SWIFT_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/src/external/swift")
	file(GLOB SWIFTUI_SOURCES CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/SwiftUI/*.swift")
	add_darling_swift_library(SwiftUI
		FRAMEWORK
		SOURCES ${SWIFTUI_SOURCES}
		MODULES AppKit Combine CoreText CoreGraphics os Foundation Dispatch CoreFoundation ObjectiveC Darwin
		FLAGS
			-Xcc -fmodule-map-file=${CMAKE_SOURCE_DIR}/src/external/swift/overlays/shims/overlay-shims.modulemap
			-Xcc -fmodule-map-file=${CMAKE_CURRENT_SOURCE_DIR}/SwiftPM/PomletOSLog/module.modulemap
			-Xcc -I${CMAKE_SOURCE_DIR}/src/frameworks/CoreServices/include
		LIBRARIES AppKit Foundation
		# Apple declares ForEach in SwiftUICore, so its unconstrained SwiftUI extensions mangle with an extension
		# context. Here both live in one module; the list gives those functions Apple's names too.
		LINK_FLAGS "-Wl,-reexport_library,${CMAKE_CURRENT_BINARY_DIR}/AppIntents -Wl,-alias_list,${CMAKE_CURRENT_SOURCE_DIR}/swiftui-aliases.txt")
	# AppIntents keeps the generated aliases for SwiftUI symbols this runtime does not define yet.
	add_dependencies(swiftSwiftUI AppIntents)
endif()
