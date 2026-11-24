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
