cmake_minimum_required(VERSION 3.18)
project(oriel-native-auth-session C)
include(GNUInstallDirs)

find_package(PkgConfig REQUIRED)
pkg_check_modules(GIO REQUIRED IMPORTED_TARGET gio-unix-2.0>=2.66)
add_executable(oriel-auth-session broker.c)
target_compile_features(oriel-auth-session PRIVATE c_std_11)
target_compile_options(oriel-auth-session PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(oriel-auth-session PRIVATE PkgConfig::GIO)
configure_file(org.oriel.Authentication.desktop.in org.oriel.Authentication.desktop @ONLY)
configure_file(org.oriel.Authentication.service.in org.oriel.Authentication.service @ONLY)
install(TARGETS oriel-auth-session RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.oriel.Authentication.desktop
    DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.oriel.Authentication.service
    DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)

include(CTest)
if(BUILD_TESTING)
    find_package(Python3 REQUIRED COMPONENTS Interpreter)
    add_executable(auth-session-test-peer test-peer.c)
    target_link_libraries(auth-session-test-peer PRIVATE PkgConfig::GIO)
    add_test(NAME native-auth-session COMMAND ${Python3_EXECUTABLE}
        ${CMAKE_CURRENT_SOURCE_DIR}/test-broker.py $<TARGET_FILE:oriel-auth-session>
        $<TARGET_FILE:auth-session-test-peer>)
    set_tests_properties(native-auth-session PROPERTIES TIMEOUT 40)
endif()
