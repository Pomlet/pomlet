# ELF wrapper lifecycle regression

Run offline on Linux with the native C/C++ toolchain and CMake:

```nu
cmake -S tests/libelfloader -B /tmp/pomlet-wrapper-tests -DCMAKE_BUILD_TYPE=Debug
cmake --build /tmp/pomlet-wrapper-tests -j2
ctest --test-dir /tmp/pomlet-wrapper-tests --output-on-failure
```

CMake builds the production wrapgen program and a tiny owned ELF shared library. A custom command runs the real generator; the test includes that generated source after removing only Mach-O assembler metadata and replacing its ELF-name section with the same string. No lifecycle implementation is copied into the fixture. The real callback-table header is used, with owned callbacks and distinct handles.

Controls check unopened teardown, first function/variable access, deterministic concurrent first accesses, recursive first access, repeated teardown, unavailable callback getter/table and unexpected nil from fatal-open. Concurrent callers may temporarily open two valid references; exactly one remains until teardown, and every reference closes once. Failure controls assert the diagnostic and a nonreturning owned halt callback. CTest bounds each process to ten seconds.

This tests generated lifecycle behavior on the host. Mach-O resolver metadata, Darling loading and actual ELF providers require separate cross-build/runtime checks. It does not support concurrent unloading of a dylib while callers still use it.
