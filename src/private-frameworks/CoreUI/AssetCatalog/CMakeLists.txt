# CoreUI consumes these FAT objects through its existing OBJECTS interface.
# The catalog and bitmap decoding itself lives in the Rust crate here.
set(lzfse_sources "${CMAKE_CURRENT_SOURCE_DIR}/../../../external/lzfse/src")
add_darling_object_library(oriel_asset_codec
    LosslessBitmap.cpp
    lzfse_exact.c
    "${lzfse_sources}/lzfse_decode.c"
    "${lzfse_sources}/lzfse_decode_base.c"
    "${lzfse_sources}/lzfse_fse.c"
    "${lzfse_sources}/lzvn_decode_base.c"
)

target_include_directories(oriel_asset_codec PRIVATE "${lzfse_sources}")
# Bundled codec symbols stay private to their owning runtime framework.
target_compile_definitions(oriel_asset_codec PRIVATE LZFSE_API=)
target_compile_options(oriel_asset_codec PRIVATE
    $<$<COMPILE_LANGUAGE:CXX>:-std=c++11>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-rtti>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions>
    -fvisibility=hidden
    $<$<COMPILE_LANGUAGE:CXX>:-fvisibility-inlines-hidden>
)

add_darling_object_library(oriel_asset_catalog CheckedCatalog.cpp)
target_compile_options(oriel_asset_catalog PRIVATE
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
