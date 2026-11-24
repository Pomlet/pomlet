project(MetricKit)

remove_sdk_framework(MetricKit)

set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "1.0.0")

set(FRAMEWORK_VERSION "A")

generate_sdk_framework(MetricKit
    VERSION ${FRAMEWORK_VERSION}
    HEADER "include/MetricKit"
)

add_framework(MetricKit
    FAT
    CURRENT_VERSION
    VERSION ${FRAMEWORK_VERSION}

    SOURCES
        src/MXDiagnostic.m
        src/MXMetricManager.m

    DEPENDENCIES
        system
        objc
        Foundation
)
