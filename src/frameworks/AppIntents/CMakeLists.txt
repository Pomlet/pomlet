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
		src/SwiftUICompatibility.c
		src/ModernCompatibility.m
		src/OfficeDocumentCompatibility.mm

	DEPENDENCIES
		system
		objc
		Foundation
		AppKit
)

# Word strongly links these frameworks, which Darling does not implement yet. Each one is an empty
# framework that re-exports AppIntents, which defines the symbols Word imports from them (stub-libraries.txt). The
# targets are <name>_stand_in, since libAccessibility already has the target name Accessibility.
set(ORIEL_STAND_INS PhotosUI SwiftUI _StoreKit_SwiftUI)
if (NOT SWIFT_TOOLCHAIN_FOUND)
	list(APPEND ORIEL_STAND_INS Accessibility CoreTransferable WidgetKit)
endif()
foreach(stand_in ${ORIEL_STAND_INS})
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
