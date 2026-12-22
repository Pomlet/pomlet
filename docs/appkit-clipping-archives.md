# Archived view clipping

NSView preserves `clipsToBounds` in keyed archives using the native
`NSViewClipsToBoundsKeyName` key. Like the current Mac encoder, it writes the key
only for YES. Decoding restores an explicitly present value. NSCustomView also
applies the key to its constructed custom view through the public setter.
The default for a newly constructed view is unchanged.

`tests/appkit/ClippingArchiveRoundTrip.m` checks ordinary and custom views,
normal and zero height, and default/NO/YES clipping. It checks the encoded key,
decoded property, frame, and actual overflow pixels. Custom archive substitution
uses the supported `classForKeyedArchiver` API.

Build with `tools/build-view-clipping-archive-tests OUTPUT_DIR`. Run the resulting
`ClippingArchiveRoundTrip-sdk-test` directly for a round trip, with `--write DIR`
to retain archives, or with `--read DIR` to verify archives from the other runtime.

## Verified results

A Darling provider without the key loses clipping YES from a genuine Mac
archive: the property becomes NO. The corrected provider passes all 12 cases
while reading native archives and all 12 local round trips. Native macOS 26.3.1
also passes all 12 cases when reading Darling's archives. The test includes
pixel checks in each case. Both x86_64 and i386 AppKit builds retain their
export names and linked library dependencies; runtime fixtures execute x86_64.

## Limits

This repairs lost settings in view archives. It does not change how
zero-height views paint. A native probe shows that a view requesting
wantsUpdateLayer uses a backing layer and updateLayer during bitmap display,
even with wantsLayer NO. At zero height that path paints nothing, while a legacy
drawRect fallback can legitimately fill the entire dirty rectangle (see
[AppKit layer updates](appkit-update-layer.md)). Blanket clipping of all
zero-height views contradicts the native control and is not a valid replacement.
