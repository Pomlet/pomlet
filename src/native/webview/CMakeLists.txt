cmake_minimum_required(VERSION 3.18)
project(darling-native-webview C)

find_package(PkgConfig REQUIRED)
pkg_check_modules(WEBKIT REQUIRED IMPORTED_TARGET webkitgtk-6.0>=2.48 x11)
find_program(CARGO_EXECUTABLE cargo REQUIRED)

# Cargo builds the helper, the web-process extension and the portal client
# staticlib used by the bridge fixture.
set(CARGO_DIR ${CMAKE_CURRENT_BINARY_DIR}/cargo)
set(HELPER ${CMAKE_CURRENT_BINARY_DIR}/darling-native-webview)
set(EXTENSIONS ${CMAKE_CURRENT_BINARY_DIR}/web-process-extensions)
set(EXTENSION ${EXTENSIONS}/libpomlet_passkey_extension.so)
set(PORTAL ${CARGO_DIR}/release/libpomlet_native_webview.a)
file(GLOB_RECURSE RUST_SOURCES CONFIGURE_DEPENDS src/* extension/src/*)
add_custom_command(OUTPUT ${HELPER} ${EXTENSION} ${PORTAL}
    COMMAND ${CMAKE_COMMAND} -E env --unset=RUSTFLAGS
        ${CARGO_EXECUTABLE} build --release --locked --offline --quiet --workspace
        --manifest-path ${CMAKE_CURRENT_SOURCE_DIR}/Cargo.toml --target-dir ${CARGO_DIR}
    COMMAND ${CMAKE_COMMAND} -E make_directory ${EXTENSIONS}
    COMMAND ${CMAKE_COMMAND} -E copy ${CARGO_DIR}/release/darling-native-webview ${HELPER}
    COMMAND ${CMAKE_COMMAND} -E copy ${CARGO_DIR}/release/libpomlet_passkey_extension.so ${EXTENSION}
    DEPENDS ${RUST_SOURCES} Cargo.toml Cargo.lock extension/Cargo.toml passkey.js
    COMMENT "Building the native webview with Cargo"
    VERBATIM)
add_custom_target(native-webview-rust ALL DEPENDS ${HELPER} ${EXTENSION} ${PORTAL})

include(CTest)
if(BUILD_TESTING)
    pkg_check_modules(JSON_GLIB REQUIRED IMPORTED_TARGET json-glib-1.0)
    find_program(GLIB_COMPILE_RESOURCES glib-compile-resources REQUIRED)
    add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c
        COMMAND ${GLIB_COMPILE_RESOURCES} --generate-source
            --target=${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c
            --sourcedir=${CMAKE_CURRENT_SOURCE_DIR}
            ${CMAKE_CURRENT_SOURCE_DIR}/passkey.gresource.xml
        DEPENDS passkey.gresource.xml passkey.js VERBATIM)
    add_executable(native-passkey-bridge ../../../tests/native/passkey-bridge.c
        ${CMAKE_CURRENT_BINARY_DIR}/passkey-resources.c)
    target_include_directories(native-passkey-bridge PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
    target_link_libraries(native-passkey-bridge PRIVATE ${PORTAL}
        PkgConfig::WEBKIT PkgConfig::JSON_GLIB ${CMAKE_DL_LIBS} pthread m gcc_s)
    # The staticlib carries bindings newer than the installed WebKit; drop them unused.
    target_link_options(native-passkey-bridge PRIVATE -Wl,--gc-sections)
    add_dependencies(native-passkey-bridge native-webview-rust)
    add_executable(native-webview-pixels ../../../tests/native/image-pixels.c)
    target_link_libraries(native-webview-pixels PRIVATE PkgConfig::WEBKIT)
    find_package(Python3 REQUIRED COMPONENTS Interpreter)
    find_program(XVFB Xvfb REQUIRED)
    find_program(OPENSSL openssl REQUIRED)
    find_library(X11_LIBRARY X11 REQUIRED)
    find_library(XTST_LIBRARY Xtst REQUIRED)
    add_test(NAME native-webview COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
        ${HELPER} ${X11_LIBRARY} ${XVFB}
        ${CMAKE_CURRENT_BINARY_DIR}/test-output ${OPENSSL} --test-input --xtst-library ${XTST_LIBRARY})
    add_test(NAME native-webview-stores COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
        ${HELPER} ${X11_LIBRARY} ${XVFB}
        ${CMAKE_CURRENT_BINARY_DIR}/test-stores-output ${OPENSSL}
        --fixture webview-stores.py)
    set_tests_properties(native-webview native-webview-stores PROPERTIES TIMEOUT 100)
    add_test(NAME native-webview-passkeys COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
        ${HELPER} ${X11_LIBRARY} ${XVFB}
        ${CMAKE_CURRENT_BINARY_DIR}/test-passkey-output ${OPENSSL}
        --fixture webview-passkeys.py)
    set_tests_properties(native-webview-passkeys PROPERTIES TIMEOUT 100)
    set(WESTON "" CACHE FILEPATH "Optional Weston executable for compositor integration")
    if(WESTON)
        add_test(NAME native-webview-weston COMMAND ${Python3_EXECUTABLE}
            ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
            ${HELPER} ${X11_LIBRARY} ${XVFB}
            ${CMAKE_CURRENT_BINARY_DIR}/test-weston-output ${OPENSSL}
            --weston ${WESTON} --scene-pixels $<TARGET_FILE:native-webview-pixels>)
        add_test(NAME native-webview-stage COMMAND ${Python3_EXECUTABLE}
            ${CMAKE_CURRENT_SOURCE_DIR}/../../../tests/native/run-webview.py
            ${HELPER} ${X11_LIBRARY} ${XVFB}
            ${CMAKE_CURRENT_BINARY_DIR}/test-stage-output ${OPENSSL}
            --weston ${WESTON} --scene-pixels $<TARGET_FILE:native-webview-pixels>
            --fixture webview-stage.py)
        set_tests_properties(native-webview-weston native-webview-stage PROPERTIES TIMEOUT 100)
    endif()
endif()

include(GNUInstallDirs)
# The helper loads extensions from a directory beside its own executable.
install(PROGRAMS ${HELPER} DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/pomlet)
install(FILES ${EXTENSION} DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/pomlet/web-process-extensions)
