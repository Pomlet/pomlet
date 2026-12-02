cmake_minimum_required(VERSION 3.13)
project(PomletConstraintLayoutTests CXX)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Debug CACHE STRING "Build type" FORCE)
endif()

get_filename_component(repo_root "${CMAKE_CURRENT_SOURCE_DIR}/../../.." ABSOLUTE)
set(layout_headers "${repo_root}/src/external/cocotron/AppKit/private-include/constraint-layout")

add_executable(ConstraintLinearRows-test LinearRows.cpp)
target_include_directories(ConstraintLinearRows-test PRIVATE
    "${layout_headers}" "${layout_headers}/vendor"
)
set_target_properties(ConstraintLinearRows-test PROPERTIES
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED YES
    CXX_EXTENSIONS NO
)

enable_testing()
add_test(NAME constraint-linear-rows COMMAND ConstraintLinearRows-test)

add_executable(ConstraintLexicographicErrors-test LexicographicErrors.cpp)
target_include_directories(ConstraintLexicographicErrors-test PRIVATE
    "${layout_headers}" "${layout_headers}/vendor"
)
set_target_properties(ConstraintLexicographicErrors-test PROPERTIES
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED YES
    CXX_EXTENSIONS NO
)
add_test(NAME constraint-lexicographic-errors COMMAND ConstraintLexicographicErrors-test)

add_executable(ConstraintRowOperations-test RowOperations.cpp)
target_include_directories(ConstraintRowOperations-test PRIVATE "${layout_headers}/vendor")
set_target_properties(ConstraintRowOperations-test PROPERTIES
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED YES
    CXX_EXTENSIONS NO
)
add_test(NAME constraint-row-operations COMMAND ConstraintRowOperations-test)

add_executable(ConstraintRequiredConflictRecovery-test RequiredConflictRecovery.cpp)
target_include_directories(ConstraintRequiredConflictRecovery-test PRIVATE
    "${layout_headers}" "${layout_headers}/vendor"
)
set_target_properties(ConstraintRequiredConflictRecovery-test PROPERTIES
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED YES
    CXX_EXTENSIONS NO
)
add_test(NAME constraint-required-conflict-recovery COMMAND ConstraintRequiredConflictRecovery-test)
