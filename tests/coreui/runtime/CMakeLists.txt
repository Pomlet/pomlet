cmake_minimum_required(VERSION 3.13)
project(PomletCatalogRuntimeTests C)

get_filename_component(repo_root "${CMAKE_CURRENT_SOURCE_DIR}/../../.." ABSOLUTE)
add_executable(ColoredImage ColoredImage.c)
target_compile_options(ColoredImage PRIVATE -UNDEBUG)
target_link_libraries(ColoredImage PRIVATE "-framework CoreGraphics" "-framework CoreFoundation")

set(POMLET_CATALOG_PROVIDER "" CACHE FILEPATH "Built CoreUI provider or isolated facade dylib")
if(POMLET_CATALOG_PROVIDER)
    add_executable(CatalogFacade CatalogFacade.m)
    set_source_files_properties(CatalogFacade.m PROPERTIES LANGUAGE C)
    target_compile_options(CatalogFacade PRIVATE -x objective-c -UNDEBUG -fblocks)
    target_include_directories(CatalogFacade PRIVATE
        "${repo_root}/src/private-frameworks/CoreUI/include/CoreUI"
    )
    target_link_libraries(CatalogFacade PRIVATE "${POMLET_CATALOG_PROVIDER}"
        "-framework CoreGraphics" "-framework Foundation"
    )
endif()

add_executable(BundleImage BundleImage.m)
set_source_files_properties(BundleImage.m PROPERTIES LANGUAGE C)
target_compile_options(BundleImage PRIVATE -x objective-c -UNDEBUG -fblocks)
target_link_libraries(BundleImage PRIVATE
    "-framework AppKit" "-framework CoreGraphics" "-framework Foundation"
)

add_executable(BundleTwoX BundleTwoX.m)
set_source_files_properties(BundleTwoX.m PROPERTIES LANGUAGE C)
target_compile_options(BundleTwoX PRIVATE -x objective-c -UNDEBUG -fblocks)
target_link_libraries(BundleTwoX PRIVATE
    "-framework AppKit" "-framework CoreGraphics" "-framework Foundation"
)

if(POMLET_CATALOG_PROVIDER)
    add_executable(MailFamily MailFamily.m)
    set_source_files_properties(MailFamily.m PROPERTIES LANGUAGE C)
    target_compile_options(MailFamily PRIVATE -x objective-c -UNDEBUG -fblocks)
    target_include_directories(MailFamily PRIVATE
        "${repo_root}/src/private-frameworks/CoreUI/include/CoreUI"
    )
    target_link_libraries(MailFamily PRIVATE "${POMLET_CATALOG_PROVIDER}"
        "-framework AppKit" "-framework CoreGraphics" "-framework Foundation"
    )
endif()

if(POMLET_CATALOG_PROVIDER)
    add_executable(FolderConsumer FolderConsumer.m)
    set_source_files_properties(FolderConsumer.m PROPERTIES LANGUAGE C)
    target_compile_options(FolderConsumer PRIVATE -x objective-c -UNDEBUG -fblocks)
    target_include_directories(FolderConsumer PRIVATE
        "${repo_root}/src/private-frameworks/CoreUI/include/CoreUI"
    )
    target_link_libraries(FolderConsumer PRIVATE "${POMLET_CATALOG_PROVIDER}"
        "-framework AppKit" "-framework CoreGraphics" "-framework Foundation"
    )
endif()
