cmake_minimum_required(VERSION 3.18)
project(pomlet-native-auth-session C)
include(GNUInstallDirs)

find_package(PkgConfig REQUIRED)
pkg_check_modules(GIO REQUIRED IMPORTED_TARGET gio-unix-2.0>=2.66)
add_executable(pomlet-auth-session broker.c)
target_compile_features(pomlet-auth-session PRIVATE c_std_11)
target_compile_options(pomlet-auth-session PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(pomlet-auth-session PRIVATE PkgConfig::GIO)
configure_file(org.pomlet.Authentication.desktop.in org.pomlet.Authentication.desktop @ONLY)
configure_file(org.pomlet.Authentication.service.in org.pomlet.Authentication.service @ONLY)
install(TARGETS pomlet-auth-session RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.pomlet.Authentication.desktop
    DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.pomlet.Authentication.service
    DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)

include(CTest)
if(BUILD_TESTING)
    find_package(Python3 REQUIRED COMPONENTS Interpreter)
    add_executable(auth-session-test-peer test-peer.c)
    target_link_libraries(auth-session-test-peer PRIVATE PkgConfig::GIO)
    add_test(NAME native-auth-session COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/test-broker.py $<TARGET_FILE:pomlet-auth-session>
        $<TARGET_FILE:auth-session-test-peer>)
    set_tests_properties(native-auth-session PROPERTIES TIMEOUT 40)
endif()
