# Bundle catalog images

`NSBundle.imageForResource:` preserves ordinary image-file precedence, then loads genuine checked catalog crops from Assets.car. The bundle association owns one facade; file fingerprint changes replace it. Returned NSImages and bitmap representations own their pixels independently. No process-wide image cache is added.

Default 100 and 200 variants are requested explicitly. A valid 1x can be used when 2x is missing or unsupported. A 200-only asset is loaded when 100 is NotFound, using its real pixel dimensions and derived point size; a synthetic 1x representation is never created. Unsupported or malformed required data and unknown names return nil. Conflicting point sizes are rejected.

There is no empty 18-point fallback image. Template/inset interpretation and other unsupported catalog formats remain outside this change; the three observed native controls report isTemplate=false. AppKit declares a dependency on CoreUI for this lookup.

## Verification

The facade runtime CMake project (`tests/coreui/runtime`) adds `BundleImage` and `BundleTwoX` public-SDK executables. Inputs are disposable validated bundles or an existing installed framework bundle plus external ResourceKey files. No vendor catalog or pixels are committed.

A provider with the empty 18-point fallback fails the authored 20-point/real-representation gate. The CoreUI/AppKit/Onyx2D providers pass the full catalog: an original 20-point transparent crop and positive 18/16-point assets with real 100+200 representations. Separate 200-only bundles prove logical 18/16 size, exact native 5184/2048-byte providers, bitmapInfo 1/5, copied-image/provider lifetime and drawing at both scales. A disposable ordinary 1px file overrides the same catalog key. Unknown names are nil.
