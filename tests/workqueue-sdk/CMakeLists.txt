cmake_minimum_required(VERSION 3.14)
project(PomletWorkqueueSemaphoreTests C)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Debug CACHE STRING "Build type" FORCE)
endif()
get_filename_component(repo_root "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(emulation "${repo_root}/src/external/xnu/darling/src/libsystem_kernel/emulation")
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/include/darling")
file(CREATE_LINK "${emulation}/include"
    "${CMAKE_CURRENT_BINARY_DIR}/include/darling/emulation" SYMBOLIC)

add_executable(WorkqSemaphore-test WorkqSemaphore.c)
target_include_directories(WorkqSemaphore-test PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/include")
target_compile_options(WorkqSemaphore-test PRIVATE -UNDEBUG)
enable_testing()
add_test(NAME workqueue-semaphore COMMAND WorkqSemaphore-test)

find_package(Threads REQUIRED)
add_executable(WorkqSemaphoreStress-test WorkqSemaphoreStress.c)
target_include_directories(WorkqSemaphoreStress-test PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/include")
target_compile_options(WorkqSemaphoreStress-test PRIVATE -UNDEBUG)
target_link_libraries(WorkqSemaphoreStress-test PRIVATE Threads::Threads)
add_test(NAME workqueue-semaphore-stress COMMAND WorkqSemaphoreStress-test)

add_executable(WorkqSemaphoreDeadline-test WorkqSemaphoreDeadline.c)
target_include_directories(WorkqSemaphoreDeadline-test PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/include")
target_compile_options(WorkqSemaphoreDeadline-test PRIVATE -UNDEBUG)
target_link_libraries(WorkqSemaphoreDeadline-test PRIVATE Threads::Threads)
add_test(NAME workqueue-semaphore-deadline COMMAND WorkqSemaphoreDeadline-test)
set_tests_properties(workqueue-semaphore workqueue-semaphore-stress
    workqueue-semaphore-deadline PROPERTIES TIMEOUT 10)
