# Reused workqueue stacks

Darling parks a workqueue worker inside `workq_kernreturn` and jumps back to
`_start_wqthread` when work arrives. Every entry must reset the Darwin stack;
a jump alone retains the previous entry and syscall frames. A long lived worker
then reaches its guard page even when each individual job uses little stack.

The mldr allocator places the pthread object at the top of the Darwin worker
stack. The trampoline restores SP from that `self` argument, aligns it to 16
bytes, and clears the frame pointer before entering libpthread. Stack guards and
worker stack sizes remain in force. The third argument remains the stack bottom.

The x86_64 target uses R11 so changing SP and clearing RBP cannot destroy it.
On i386 all six argument registers are occupied. The trampoline reads its target
from the old frame into EBP first, transfers it through the restored stack, clears
EBP, and returns into the target. The transfer consumes its temporary word, so
libpthread receives the expected aligned SP with all six arguments preserved.

## Regression

`tests/workqueue-sdk/WorkerStack.m` uses public Foundation, dispatch, pthread and
Mach APIs. Build it against a macOS SDK with blocks and manual reference counting,
and link Foundation. The same binary can run on native macOS and Darling.

Each job records its worker ID, a local stack address and a monotonic timestamp,
then checks a nonexistent owned test path. The main thread waits for completion
and delays the next enqueue to allow the worker to park. Addresses are compared
only within one worker; the first observation is excluded because initial entry
and reuse may have different paths. At least 17 observations on one worker are
required. Lack of reuse is inconclusive, not a passing result. The fixture stops
at 64 KiB of drift before approaching the worker's guard.

The SDK 26.2 x86_64 fixture reproduced 576 bytes of loss per reuse on Darling,
stopping at 65,664 bytes. Native macOS completed 128 jobs with zero drift. The
fixed Darling kernel completed 128 jobs on one worker with zero drift and all
file checks passing. Both architectures compile; emitted trampolines preserve
the special entry ABI. The rebuilt kernel retains its 1,379 x86_64 and 1,453
i386 external symbols. The runtime regression exercises x86_64; i386 has compile
and disassembly coverage only.

This fixes the Word launch worker's guard overflow. It does not prove editor
rendering, editing, saving or reopening; those require a separate Word workflow.
