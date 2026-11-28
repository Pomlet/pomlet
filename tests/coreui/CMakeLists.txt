cmake_minimum_required(VERSION 3.13)
project(OrielAssetCodecTests C CXX)

get_filename_component(repo_root "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(codec "${repo_root}/src/external/lzfse/src")
set(asset_catalog "${repo_root}/src/private-frameworks/CoreUI/AssetCatalog")
include("${repo_root}/cmake/darling_cargo.cmake")
cargo_staticlib(asset_catalog_rust "${asset_catalog}" oriel_asset_catalog)

add_library(owned_lzfse STATIC
    "${codec}/lzfse_decode.c"
    "${codec}/lzfse_decode_base.c"
    "${codec}/lzfse_encode.c"
    "${codec}/lzfse_encode_base.c"
    "${codec}/lzfse_fse.c"
    "${codec}/lzvn_decode_base.c"
    "${codec}/lzvn_encode_base.c"
    "${asset_catalog}/lzfse_exact.c"
)
target_include_directories(owned_lzfse PUBLIC "${codec}")
set_property(TARGET asset_catalog_rust PROPERTY INTERFACE_LINK_LIBRARIES owned_lzfse)

add_library(owned_asset_codec STATIC "${asset_catalog}/LosslessBitmap.cpp")
target_include_directories(owned_asset_codec PUBLIC "${asset_catalog}")
target_link_libraries(owned_asset_codec PUBLIC asset_catalog_rust owned_lzfse)
target_compile_features(owned_asset_codec PUBLIC cxx_std_11)
target_compile_options(owned_asset_codec PRIVATE -fno-rtti -fno-exceptions)

add_executable(LosslessBitmap-test LosslessBitmap.cpp)
target_compile_options(LosslessBitmap-test PRIVATE -UNDEBUG)
target_link_libraries(LosslessBitmap-test PRIVATE owned_asset_codec owned_lzfse)

foreach(target owned_lzfse owned_asset_codec LosslessBitmap-test)
    target_compile_options(${target} PRIVATE
        -O1 -g -fsanitize=address -fno-omit-frame-pointer
    )
endforeach()
target_link_options(LosslessBitmap-test PRIVATE -fsanitize=address)

enable_testing()
add_test(NAME lossless-bitmap COMMAND LosslessBitmap-test)
set_tests_properties(lossless-bitmap PROPERTIES
    ENVIRONMENT "ASAN_OPTIONS=detect_leaks=1"
)

set(bom_sources "${repo_root}/src/external/xcbuild/Libraries/libbom")
set(car_headers "${repo_root}/src/external/xcbuild/Libraries/libcar/Headers")
set(util_headers "${repo_root}/src/external/xcbuild/Libraries/libutil/Headers")
add_library(owned_asset_catalog STATIC "${asset_catalog}/CheckedCatalog.cpp")
target_link_libraries(owned_asset_catalog PUBLIC owned_asset_codec)
target_compile_options(owned_asset_catalog PRIVATE
    -O1 -g -fsanitize=address -fno-omit-frame-pointer
)

# libbom only writes the test fixtures; the reader under test does not use it.
add_executable(Catalog-test Catalog.cpp
    "${bom_sources}/Sources/bom.c"
    "${bom_sources}/Sources/bom_tree.c"
    "${bom_sources}/Sources/bom_memory.c"
)
target_include_directories(Catalog-test PRIVATE
    "${bom_sources}/Headers" "${car_headers}" "${util_headers}"
)
target_compile_options(Catalog-test PRIVATE
    -O1 -g -UNDEBUG -fsanitize=address -fno-omit-frame-pointer
)
target_link_options(Catalog-test PRIVATE -fsanitize=address)
target_link_libraries(Catalog-test PRIVATE owned_asset_catalog owned_lzfse)

add_test(NAME checked-catalog COMMAND Catalog-test)
set_tests_properties(checked-catalog PROPERTIES
    ENVIRONMENT "ASAN_OPTIONS=detect_leaks=1"
)

add_executable(Method2Bitmap-test Method2Bitmap.cpp)
target_compile_options(Method2Bitmap-test PRIVATE
    -O1 -g -UNDEBUG -fsanitize=address,undefined -fno-omit-frame-pointer
)
target_link_options(Method2Bitmap-test PRIVATE -fsanitize=address,undefined)
target_link_libraries(Method2Bitmap-test PRIVATE owned_asset_codec owned_lzfse)
target_compile_options(owned_asset_codec PRIVATE -fsanitize=undefined)
target_link_options(LosslessBitmap-test PRIVATE -fsanitize=undefined)
target_link_options(Catalog-test PRIVATE -fsanitize=undefined)

add_test(NAME method2-bitmap COMMAND Method2Bitmap-test)
set_tests_properties(method2-bitmap PROPERTIES
    ENVIRONMENT "ASAN_OPTIONS=detect_leaks=1"
)

add_executable(PalettedBitmap-test PalettedBitmap.cpp)
target_compile_options(PalettedBitmap-test PRIVATE
    -O1 -g -UNDEBUG -fsanitize=address,undefined -fno-omit-frame-pointer
)
target_link_options(PalettedBitmap-test PRIVATE -fsanitize=address,undefined)
target_link_libraries(PalettedBitmap-test PRIVATE owned_asset_codec owned_lzfse)

add_test(NAME paletted-bitmap COMMAND PalettedBitmap-test)
set_tests_properties(paletted-bitmap PROPERTIES
    ENVIRONMENT "ASAN_OPTIONS=detect_leaks=1"
)
