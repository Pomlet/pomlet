# Gray images with trailing padding

The monochrome image reader accepts 8-bit components with 16 bits per pixel and alpha mode NoneSkipLast. It uses the gray byte for all RGB channels, ignores the trailing padding byte and returns opaque alpha 255. The existing bounds-checked gray-pair decoder is reused. Straight/premultiplied gray-alpha behavior and invalid-span zero initialization remain unchanged. No new public API or color-profile conversion is introduced.

GraySkipImage is a public SDK control with two rows, non255 padding bytes and extra row stride. It checks image metadata, named gray color-space identity, unchanged provider bytes, copy ownership and eventual provider release. Copy and normal drawing must equal an equivalent G8 image with strict opaque alpha. This avoids assuming a particular native profile-conversion result.

Its Darling-only variant checks truncated providers and invalid source spans through the real selected decoder; failed reads must retain zeroed output rather than read outside provider storage. This is an owned reader safety contract, not a claimed native malformed-provider policy.

Native catalog GA2x uses raw CGImage bitmapInfo 5/monochrome data. That primitive's opaque padding semantics do not establish NSImage catalog-wrapper transparency: a separate all-zero catalog image rendered transparently in native NSImage controls. That consumer boundary remains separate and is not changed here.

The native public SDK control passed. The exact deployed row-batching provider relinked byte for byte; the candidate replaces only O2Image.m.o among 91 objects. Both architectures retain all export names/flags, imports and dependencies. Seven existing named-gray, mask, coverage and clip regression clients passed against the private candidate.

Both clients reject this format (exit 21) on the callback-lifetime prerequisite provider alone. The combined candidate passes the unchanged strict SDK fixture and owned short-provider/invalid-span checks, including exact final provider cleanup. The combined step changes only O2Image.m.o relative to the verified callback prerequisite; exports, imports and dependencies remain unchanged. Seven existing named-gray, coverage, mask and clip regressions and the portable provider-lifetime control pass against the combined candidate.
