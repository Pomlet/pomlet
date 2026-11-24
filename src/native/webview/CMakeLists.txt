cmake_minimum_required(VERSION 3.18)
project(darling-native-webview C)

find_package(PkgConfig REQUIRED)
pkg_check_modules(WEBKIT REQUIRED IMPORTED_TARGET webkitgtk-6.0>=2.48 x11)
pkg_check_modules(WEBKIT_EXTENSION REQUIRED IMPORTED_TARGET webkitgtk-web-process-extension-6.0>=2.48)
pkg_check_modules(JSON_GLIB REQUIRED IMPORTED_TARGET json-glib-1.0)
find_program(GLIB_COMPILE_RESOURCES glib-compile-resources REQUIRED)
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c
    COMMAND ${GLIB_COMPILE_RESOURCES} --generate-source
        --target=${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c
        --sourcedir=${CMAKE_CURRENT_SOURCE_DIR}
        ${CMAKE_CURRENT_SOURCE_DIR}/passkey.gresource.xml
    DEPENDS passkey.gresource.xml passkey.js VERBATIM)
add_library(oriel-passkey-extension MODULE passkey-extension.c)
target_compile_features(oriel-passkey-extension PRIVATE c_std_11)
target_compile_options(oriel-passkey-extension PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(oriel-passkey-extension PRIVATE PkgConfig::WEBKIT_EXTENSION)
set_target_properties(oriel-passkey-extension PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/web-process-extensions)

add_executable(darling-native-webview helper.c passkey-portal.c
    ${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c)
target_compile_features(darling-native-webview PRIVATE c_std_11)
target_compile_options(darling-native-webview PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(darling-native-webview PRIVATE PkgConfig::WEBKIT PkgConfig::JSON_GLIB)
add_dependencies(darling-native-webview oriel-passkey-extension)

include(CTest)
if(BUILD_TESTING)
    add_executable(native-passkey-bridge ../../../tests/native/passkey-bridge.c
        passkey-portal.c ${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c)
    target_include_directories(native-passkey-bridge PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
    target_link_libraries(native-passkey-bridge PRIVATE PkgConfig::WEBKIT PkgConfig::JSON_GLIB)
    add_dependencies(native-passkey-bridge oriel-passkey-extension)
    add_executable(native-webview-pixels ../../../tests/native/image-pixels.c)
    target_link_libraries(native-webview-pixels PRIVATE PkgConfig::WEBKIT)
    find_package(Python3 REQUIRED COMPONENTS Interpreter)
    find_program(XVFB Xvfb REQUIRED)
    find_program(OPENSSL openssl REQUIRED)
    find_library(X11_LIBRARY X11 REQUIRED)
    find_library(XTST_LIBRARY Xtst REQUIRED)
    add_test(NAME native-webview COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
        $<TARGET_FILE:darling-native-webview> ${X11_LIBRARY} ${XVFB}
        ${CMAKE_CURRENT_BINARY_DIR}/test-output ${OPENSSL} --test-input --xtst-library ${XTST_LIBRARY})
    add_test(NAME native-webview-stores COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
        $<TARGET_FILE:darling-native-webview> ${X11_LIBRARY} ${XVFB}
        ${CMAKE_CURRENT_BINARY_DIR}/test-stores-output ${OPENSSL}
        --fixture webview-stores.py)
    set_tests_properties(native-webview native-webview-stores PROPERTIES TIMEOUT 100)
    add_test(NAME native-webview-passkeys COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
        $<TARGET_FILE:darling-native-webview> ${X11_LIBRARY} ${XVFB}
        ${CMAKE_CURRENT_BINARY_DIR}/test-passkey-output ${OPENSSL}
        --fixture webview-passkeys.py)
    set_tests_properties(native-webview-passkeys PROPERTIES TIMEOUT 100)
    set(WESTON "" CACHE FILEPATH "Optional Weston executable for compositor integration")
    if(WESTON)
        add_test(NAME native-webview-weston COMMAND ${Python3_EXECUTABLE}
            ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
            $<TARGET_FILE:darling-native-webview> ${X11_LIBRARY} ${XVFB}
            ${CMAKE_CURRENT_BINARY_DIR}/test-weston-output ${OPENSSL}
            --weston ${WESTON} --scene-pixels $<TARGET_FILE:native-webview-pixels>)
        set_tests_properties(native-webview-weston PROPERTIES TIMEOUT 100)
    endif()
endif()

include(GNUInstallDirs)
# The helper loads extensions from a directory beside its own executable.
install(TARGETS darling-native-webview RUNTIME DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/oriel)
install(TARGETS oriel-passkey-extension LIBRARY DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/oriel/web-process-extensions)
install(PROGRAMS broker.py DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/oriel RENAME webview-broker)
