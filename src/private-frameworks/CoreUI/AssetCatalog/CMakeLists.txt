# CoreUI consumes these FAT objects through its existing OBJECTS interface.
set(lzfse_sources "${CMAKE_CURRENT_SOURCE_DIR}/../../../external/lzfse/src")
add_darling_object_library(oriel_asset_codec
    LosslessBitmap.cpp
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

set(bom_sources "${CMAKE_CURRENT_SOURCE_DIR}/../../../external/xcbuild/Libraries/libbom")
set(car_headers "${CMAKE_CURRENT_SOURCE_DIR}/../../../external/xcbuild/Libraries/libcar/Headers")
set(util_headers "${CMAKE_CURRENT_SOURCE_DIR}/../../../external/xcbuild/Libraries/libutil/Headers")
add_darling_object_library(oriel_asset_catalog
    CheckedCatalog.cpp
    "${bom_sources}/Sources/bom.c"
    "${bom_sources}/Sources/bom_tree.c"
)
target_include_directories(oriel_asset_catalog PRIVATE
    "${bom_sources}/Headers" "${car_headers}" "${util_headers}"
)
target_compile_options(oriel_asset_catalog PRIVATE
    $<$<COMPILE_LANGUAGE:CXX>:-std=c++11>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-rtti>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions>
    -fvisibility=hidden
    $<$<COMPILE_LANGUAGE:CXX>:-fvisibility-inlines-hidden>
)
