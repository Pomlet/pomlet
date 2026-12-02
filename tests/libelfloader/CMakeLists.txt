cmake_minimum_required(VERSION 3.13)
project(PomletWrapperLifecycleTests C CXX)

get_filename_component(repo_root "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
find_package(Threads REQUIRED)

add_executable(wrapgen "${repo_root}/src/libelfloader/wrapgen/wrapgen.cpp")
target_compile_features(wrapgen PRIVATE cxx_std_11)
target_link_libraries(wrapgen PRIVATE ${CMAKE_DL_LIBS})

add_library(owned_elf_fixture SHARED Fixture.c)
set(generated_wrapper "${CMAKE_CURRENT_BINARY_DIR}/wrapper.c")
set(native_wrapper "${CMAKE_CURRENT_BINARY_DIR}/wrapper.native.c")
add_custom_command(
    OUTPUT "${native_wrapper}" "${generated_wrapper}" "${CMAKE_CURRENT_BINARY_DIR}/variables.h"
    COMMAND wrapgen "$<TARGET_FILE:owned_elf_fixture>"
        "${generated_wrapper}" "${CMAKE_CURRENT_BINARY_DIR}/variables.h"
    COMMAND "${CMAKE_COMMAND}" "-DINPUT=${generated_wrapper}"
        "-DOUTPUT=${native_wrapper}" "-DELF_NAME=$<TARGET_FILE_NAME:owned_elf_fixture>"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/NativeWrapper.cmake"
    DEPENDS wrapgen owned_elf_fixture NativeWrapper.cmake
    VERBATIM
)

add_executable(WrapperLifecycle-test Lifecycle.c "${native_wrapper}")
# Lifecycle.c includes the generated wrapper to exercise its private teardown.
set_source_files_properties("${native_wrapper}" PROPERTIES HEADER_FILE_ONLY TRUE)
target_include_directories(WrapperLifecycle-test PRIVATE
    "${CMAKE_CURRENT_BINARY_DIR}" "${repo_root}/src/startup/mldr/elfcalls")
target_compile_options(WrapperLifecycle-test PRIVATE -UNDEBUG)
target_compile_features(WrapperLifecycle-test PRIVATE c_std_11)
target_link_libraries(WrapperLifecycle-test PRIVATE Threads::Threads)

enable_testing()
foreach(mode unused sequential concurrent recursive)
    add_test(NAME wrapper-${mode} COMMAND WrapperLifecycle-test ${mode})
    set_tests_properties(wrapper-${mode} PROPERTIES TIMEOUT 10)
endforeach()
foreach(mode missing-getter missing-table null-open)
    add_test(NAME wrapper-${mode} COMMAND "${CMAKE_COMMAND}"
        "-DPROGRAM=$<TARGET_FILE:WrapperLifecycle-test>" "-DMODE=${mode}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/Failure.cmake")
    set_tests_properties(wrapper-${mode} PROPERTIES TIMEOUT 10)
endforeach()
