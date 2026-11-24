# Bundle catalog images

`NSBundle.imageForResource:` preserves ordinary image-file precedence, then loads genuine checked catalog crops from Assets.car. The bundle association owns one facade; file fingerprint changes replace it. Returned NSImages and bitmap representations own their pixels independently. No process-wide image cache is added.

Default100 and200 variants are requested explicitly. A valid1x can be used when2x is missing or unsupported. A200-only asset is loaded when100 is NotFound, using its real pixel dimensions and derived point size; a synthetic1x representation is never created. Unsupported or malformed required data and unknown names return nil. Conflicting point sizes are rejected.

The previous empty18-point TCID fallback is removed. Existing drawing-handler WIP is preserved separately. Template/inset interpretation and other unsupported catalog formats remain outside this slice; the three observed native controls report isTemplate=false.

## Verification

The facade runtime CMake project adds `BundleImage` and `BundleTwoX` public-SDK executables. Inputs are disposable validated bundles or the existing owned Word framework plus external ResourceKey files. No vendor catalog or pixels are committed.

Baseline returns the empty18-point image and fails the authored20-point/real-representation gate. The production CoreUI/AppKit pair with final Onyx passes the full catalog: original20-point transparent crop and positive18/16-point assets with real100+200 representations. Separate200-only bundles prove logical18/16 size, exact native5184/2048-byte providers, bitmapInfo1/5, copied-image/provider lifetime and drawing at both scales. A disposable ordinary1px file overrides the same catalog key. Unknown names are nil.

Production AppKit is rebuilt from the byte-identical fb298 exposure-provider cache; only NSImage.m.o changes. Its new declared dependency is CoreUI. Runtime dyld logs identify the actual private production CoreUI/AppKit/Onyx copies used by the final gates. This is library/SDK proof; Word ribbon visual verification is a separate deployment gate.
