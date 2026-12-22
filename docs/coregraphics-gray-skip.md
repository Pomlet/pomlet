# Gray images with trailing padding

The monochrome image reader accepts 8-bit components with 16 bits per pixel and alpha mode NoneSkipLast. It uses the gray byte for all RGB channels, ignores the trailing padding byte and returns opaque alpha 255. The existing bounds-checked gray-pair decoder is reused. Straight/premultiplied gray-alpha behavior and invalid-span zero initialization remain unchanged. No new public API or color-profile conversion is introduced.

`tests/coregraphics/GraySkipImage.m` is a public SDK control with two rows, non-255 padding bytes and extra row stride. It checks image metadata, named gray color-space identity, unchanged provider bytes, copy ownership and eventual provider release. Copy and normal drawing must equal an equivalent G8 image with strict opaque alpha. This avoids assuming a particular native profile-conversion result.

Its Darling-only variant checks truncated providers and invalid source spans through the real selected decoder; failed reads must retain zeroed output rather than read outside provider storage. This is an owned reader safety contract, not a claimed native malformed-provider policy.

Native catalog GA 2x uses raw CGImage bitmapInfo 5/monochrome data. That primitive's opaque padding semantics do not establish NSImage catalog-wrapper transparency: a separate all-zero catalog image rendered transparently in native NSImage controls. That consumer boundary remains separate and is not changed here.

The public SDK control passes on native macOS and Darling. The previous provider rejects this format (exit 21) in both the public and Darling-only variants. Both architectures retain all export names/flags, imports and dependencies. Existing named-gray, mask, coverage, clip and provider-lifetime regression clients pass.
