# Swift async frames in x86-64 compact unwind

While unwinding through an exception raised beneath Swift async code, the older
unwinder read a noncanonical address containing Swift's bit 60 frame marker.
This fix addresses stack traversal only.

Darwin Swift marks saved frame pointers with bit 60. This is documented in the
[Swift frame-pointer unwinder](https://github.com/swiftlang/swift/blob/main/stdlib/public/RuntimeModule/FramePointerUnwinder.swift)
and emitted by [LLVM's x86 frame lowering](https://llvm.org/doxygen/X86FrameLowering_8cpp_source.html).
In the observed fault, clearing only that bit turned the faulting address into a
valid mapped stack address.

`CompactUnwinder_x86_64` uses a private hidden `frameAddress` helper when
locating saved registers and the frame's previous pointer, return address and
restored stack pointer. It clears only bit 60 for addressing. The stored and
publicly observable RBP value stays unchanged, including a restored caller's
marker. Other architectures, DWARF processing and exception policy are
unchanged. No new public ABI is exported.

`tools/build-swift-async-unwind-test` builds two genuine SDK consumers with the
shared Linux Darwin toolchain helper. `POMLET_SWIFT_MODE=verify` additionally
runs native controls. The Swift fixture uses actual compiler-generated async
frames both before and after `Task.yield`; no test writes a synthetic tag. The
C probe bounds its read-only discovery walk to the current pthread's stack,
then uses public `unw_getcontext`, `unw_init_local`, `unw_get_reg` and `unw_step`.
It verifies that raw tagged RBP values remain visible, traversal continues
past them, and the walk ends normally. A separate ordinary C stack checks the
untagged path.

The same Linux-built binaries pass on native macOS and corrected Darling: async
paths walk 5/7 frames with genuine tags; the ordinary path walks 3 frames with
none. The previous Darling unwinder stops after exposing the tagged frame.

Both architectures retain all public export names and flags. Only x86-64 runtime
execution is exercised.
