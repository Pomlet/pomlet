# Swift async frames in x86-64 compact unwind

Word748 raised a missing-selector exception from
`[NSWorkspace.sharedWorkspace iconForContentType:UTTypeItem]`. While inspecting
that exception, the older unwinder read a noncanonical address containing
Swift's bit 60 frame marker. This compatibility fix addresses stack traversal;
the missing icon API remains a separate consumer issue.

Darwin Swift marks saved frame pointers with bit 60. This is documented in the
[Swift frame-pointer unwinder](https://github.com/swiftlang/swift/blob/main/stdlib/public/RuntimeModule/FramePointerUnwinder.swift)
and emitted by [LLVM's x86 frame lowering](https://llvm.org/doxygen/X86FrameLowering_8cpp_source.html).
The captured Word prologue at 0x1002b05f0 sets the same marker. Its actual fault
address 0x10007ac50b912918 becomes a valid mapped stack address after clearing
only that bit. Word's UTType accessor, metadata and field-layout pointer were
already bound to the genuine Swift provider in that trace.

`CompactUnwinder_x86_64` now uses a private hidden `frameAddress` helper when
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

The same Linux-built binaries pass on native macOS and the isolated Darling
candidate: async paths 5/7 frames with genuine tags; ordinary path 3 frames with
none. The installed Darling baseline stops after exposing the tagged frame.
The candidate's actual selection was recorded with dyld loading diagnostics.

The cached and installed libunwind baselines have different hashes. Their
normalized x86-64/i386 instructions and public export names/flags match;
differences are CI diagnostic source paths, their PIC relocations, text layout
and an extra CI runpath. The candidate rebuilds only `libunwind.cpp.o`; eight
other cached objects remain byte-identical. Both architectures retain all 105
public export names and flags. Only x86-64 runtime execution was exercised.
