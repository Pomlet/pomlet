# Fork wrapper error returns

The Darling branches of the custom `__fork` assembly wrapper now recognize the
same negative error range used by the generic x86_64 syscall wrappers. They
convert the negative BSD error to a positive errno value before calling `cerror`,
which returns `-1`. The previous unsigned comparison against zero accepted every
negative value and returned the raw negative code with errno unchanged.

The i386 Darling success path also identifies a child from the emulation
function's zero return, matching x86_64. The native Darwin branches continue to
use the second return register as their parent/child flag.

`tests/startup/ForkWrapper.c` compiles against the macOS 26.2 SDK and calls the
existing `__fork` symbol directly. It checks successful parent PID/child-zero
returns, temporarily lowers its own process limit to force a genuine kernel
failure, restores the limit, verifies `-1` and positive `EAGAIN`, then verifies
another successful fork. It creates no documents and requires execution in a
separate disposable Darling process.

On x86_64 Darling the previous wrapper returns `-35` with errno `0`; the fixed
wrapper returns `-1` with errno `35` (`EAGAIN`) and passes success/recovery. Both
i386 and x86_64 assembly slices compile. i386 runtime execution and native macOS
comparison have not been performed.

Only `src/external/xnu/libsyscall/custom/__fork.S` is the tracked source for this
wrapper. Existing syscall generation copies that custom source to generated
`___fork.S` files such as `gen/bsdsyscalls/___fork.S`.
Refresh the generated source used by the build before rebuilding its object;
generated copies should not become separate handwritten fixes.

This control exercises the kernel wrapper and the actual syscall provider.
Client libSystem atfork handlers used by public libc `fork()` are a separate
execution path. Normal public forks are exercised by the FSRef concurrency
control (`tests/core-services/FSRefFork.c`); their forced resource-failure
behavior is not established here.
