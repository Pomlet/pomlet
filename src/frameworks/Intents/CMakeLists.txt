project(Intents)

remove_sdk_framework(Intents)

set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "1.0.0")

set(FRAMEWORK_VERSION "A")

generate_sdk_framework(Intents
	VERSION ${FRAMEWORK_VERSION}
	HEADER "include/Intents"
)

add_framework(Intents
	FAT
	CURRENT_VERSION
	VERSION ${FRAMEWORK_VERSION}

	SOURCES
		src/INFocusStatus.m
		src/INFocusStatusCenter.m
		src/INIntent.m
		src/INIntentResolutionResult.m
		src/INIntentResponse.m
		src/INObject.m

	DEPENDENCIES
		system
		objc
		Foundation
)
