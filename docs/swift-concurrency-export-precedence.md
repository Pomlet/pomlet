# Genuine concurrency export precedence

Generated stub exports can shadow genuine libswift_Concurrency implementations under flat namespace binding. A scoped export-trie audit identified TaskPriority metadata, MainActor.shared, task creation/allocation/switching and related APIs aliasing a four-instruction void stub at 0xfb0. The real runtime contained implementations of those same symbols. Actual debugger stepping proved TaskPriority initially invalid and later genuine; swift_task_create still entered the void stub until the complete verified intersection was removed.

About 130 such aliases each were removed from libswiftCoreFoundation, Combine and SwiftUI. Every removal matched a real nonzero export in the installed concurrency runtime and a generated stub address of 0xfb0; all remaining export names, flags and addresses were unchanged. Symbol-table entries are retained; loader binding confirms export-trie removal is sufficient.

Stub generation derives exclusions from the actual x86_64 installed libswift_Concurrency global defined symbols. With no runtime present it makes no assumptions. The explicit Swift runtime stub list also drops verified genuine concurrency names. This preserves unsupported SDK exports that have no runtime implementation.

After removal, native and Darling owned/SDK StoreKit probes pass real detached generic async execution, unsupported error propagation/catch and capture ARC. The original semaphore completion assertions were retained: the timeout was caused by no-op task creation rather than a demonstrated main-thread deadlock.

A follow-up audit of the installed Mach-O images found another 22 generated Swift overlays, including `libswiftDispatch`, with the same matching aliases; they were removed the same way, preserving all other exports. Linux-built Network and StoreKit owned/SDK async probes then pass, including with the existing priority provider. This does not establish full application compatibility.
