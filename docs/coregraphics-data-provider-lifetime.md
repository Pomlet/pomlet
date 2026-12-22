# Data-provider byte ownership

`CGDataProviderCreateWithData` retains caller bytes until its final provider release and then invokes the supplied callback exactly once with the original info, pointer and size. Image copies keep the provider alive. A NULL callback leaves byte cleanup to the caller.

A private provider subclass owns the callback without changing the base class layout or public headers. It reuses the existing direct-data initializer. The stream now uses `alloc/init` so provider teardown can close and release the stream and data before invoking the callback. Callback ownership is accepted after successful backing setup; setup failure returns nil without accepting caller byte ownership.

`CGDataProviderCopyData` creates independent bytes for direct providers. Its retained result remains valid after provider teardown invokes a callback that frees the original buffer. Native copying may share storage and delay the callback until the copied data is released; this implementation copies bytes and may release the original storage earlier. The public control permits either safe timing and requires exactly one callback after all owned references are gone. File-backed copying remains unchanged.

## Verification

`tests/coregraphics/DataProviderLifetime.m` is an unchanged public SDK fixture. It checks exact callback arguments and counts, ordinary retain/release, image-copy retention, copied data after callback overwrites and frees the original bytes, and NULL callback safety. The previous provider fails at the final callback-count assertion after all owned references are released; the fix passes. The fixture also passes on native macOS.

Native macOS retains shared storage: the callback count is zero after explicit provider/image release and one after the copied data is released. The fixture therefore accepts either safe timing instead of requiring an immediate callback.

Both architectures preserve all old exported names and flags, imports and dependencies; hidden visibility keeps the x86_64 export set unchanged. The legacy i386 runtime emits one new subclass registration symbol. Existing named-gray, coverage, mask and clip regression clients pass.
