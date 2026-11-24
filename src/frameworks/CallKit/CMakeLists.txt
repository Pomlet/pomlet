project(CallKit)

remove_sdk_framework(CallKit)

set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "1.0.0")

set(FRAMEWORK_VERSION "A")

generate_sdk_framework(CallKit
    VERSION ${FRAMEWORK_VERSION}
    HEADER "include/CallKit"
)

add_framework(CallKit
    FAT
    CURRENT_VERSION
    VERSION ${FRAMEWORK_VERSION}

    SOURCES
        src/CXCall.m
        src/CXCallObserver.m

    DEPENDENCIES
        system
        objc
        Foundation
)
