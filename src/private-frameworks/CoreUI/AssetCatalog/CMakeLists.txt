# CoreUI consumes these FAT objects through its existing OBJECTS interface.
# The catalog and bitmap decoding itself lives in the Rust crate here.
add_darling_object_library(pomlet_asset_codec LosslessBitmap.cpp)
target_compile_options(pomlet_asset_codec PRIVATE
    -std=c++11
    -fno-rtti
    -fno-exceptions
    -fvisibility=hidden
    -fvisibility-inlines-hidden
)

add_darling_object_library(pomlet_asset_catalog CheckedCatalog.cpp)
target_compile_options(pomlet_asset_catalog PRIVATE
    -std=c++11
    -fno-rtti
    -fno-exceptions
    -fvisibility=hidden
    -fvisibility-inlines-hidden
)

# Rust ships no prebuilt i686-apple-darwin standard library.
if (BUILD_TARGET_32BIT OR NOT APPLE_ARCH_64BIT STREQUAL "x86_64")
    message(FATAL_ERROR "CoreUI's Rust asset catalog needs an x86_64-only build (TARGET_i386=OFF)")
endif()
