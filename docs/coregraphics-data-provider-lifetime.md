# Data-provider byte ownership

`CGDataProviderCreateWithData` retains caller bytes until its final provider release and then invokes the supplied callback exactly once with the original info, pointer and size. Image copies keep the provider alive. A NULL callback leaves byte cleanup to the caller.

A private provider subclass owns the callback without changing the base class layout or public headers. It reuses the existing direct-data initializer. The stream now uses `alloc/init` so provider teardown can close and release the stream and data before invoking the callback. Callback ownership is accepted after successful backing setup; setup failure returns nil without accepting caller byte ownership.

`CGDataProviderCopyData` creates independent bytes for direct providers. Its retained result remains valid after provider teardown invokes a callback that frees the original buffer. Native copying may share storage and delay the callback until the copied data is released; this implementation copies bytes and may release the original storage earlier. The public control permits either safe timing and requires exactly one callback after all owned references are gone. File-backed copying remains unchanged.

## Verification

The unchanged public SDK fixture checks exact callback arguments and counts, ordinary retain/release, image-copy retention, copied data after callback overwrites and frees the original bytes, and NULL callback safety. The previous provider fails at the final callback-count assertion after all owned references are released; the private candidate passes.

The candidate relinks from the exact deployed row-batching baseline. Only O2DataProvider.m.o changes among 91 objects. Both architectures preserve all old exported names and flags, imports and dependencies; hidden visibility keeps the x86_64 export set unchanged. The legacy i386 runtime emits one new subclass registration symbol; all existing exports remain unchanged. Seven existing named-gray, coverage, mask and clip regression clients pass. The native numeric diagnostic confirmed shared-storage retention (callback count zero after explicit provider/image release, one after copied data release). The initial immediate-callback assertion was superseded by the portable ownership criterion; the revised same-source native gate passes (native-final.log).
