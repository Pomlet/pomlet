# CALayer dirty display lifecycle

`displayIfNeeded` invokes dynamic `display` only when the layer is dirty. Default display gives the delegate's `displayLayer` priority. A callback that does not supply contents remains dirty; subsequent displayIfNeeded calls invoke it again. Contents assignment, including nil to already-nil contents, clears dirty state while preserving the texture-upload dirty marker. Re-marking dirty and invoking displayIfNeeded inside the callback follows native synchronous ordering.

Layers default to nonopaque. The genuine SDK `isOpaque` selector is provided, while the historical `opaque` getter remains callable. Contents retain/release behavior is preserved.

`tests/quartzcore-sdk/Lifecycle.swift` is a genuine SDK fixture. It verifies a clean no-op, dynamic subclass dispatch, delegate priority over drawLayer, callbacks observing dirty state, unsupplied/supplied/nil contents, direct display while clean, nested dirty dispatch and contents lifetime. Compile with `tools/darwin-swiftc -parse-as-library tests/quartzcore-sdk/Lifecycle.swift -o OUTPUT_DIRECTORY/CALayerLifecycle`. Run natively or in the existing Darling compatibility environment. A provider without dirty dispatch fails with zero subclass/delegate callbacks; native macOS and Darling pass.

This change does not enable the bitmap fallback; a layer that is its own delegate and implements displayLayer takes the delegate path. Bitmap generation and renderer display preparation are tested separately (see [CALayer bitmap display fallback](calayer-bitmap-display.md)).
