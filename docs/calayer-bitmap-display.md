# CALayer bitmap display fallback

Display delegates implementing `displayLayer` own display and bypass bitmap drawing. Otherwise `layerWillDraw` runs before bitmap configuration, then dynamic `drawInContext` draws into an owned sRGB bitmap. The base draw method delegates to `drawLayer`; a subclass override controls whether to forward there.

The private helper snapshots bounds, scale and the opaque flag after layerWillDraw. Pixel extents round upward, the context scales by contentsScale and translates by the negative bounds origin, and its clip covers the rounded bitmap extent. Nonopaque bitmaps use premultiplied-first alpha; opaque bitmaps use skip-first alpha. Generated images are retained by contents assignment; context, color space and caller image references are released on normal and exceptional exits. Zero bounds clear contents without calling drawInContext.

Geometry policy is deliberately local: finite nonnegative bounds, finite origin and positive finite scale are required. Unrepresentable dimensions or allocation failure raise; scaled-origin overflow is rejected. Positive dimensions whose products underflow still receive one pixel. These exceptional/underflow choices are not claimed as measured native parity. Failure before assigning contents preserves previous contents and dirty state.

`tests/quartzcore-sdk/Bitmap.swift` passes on native macOS and Darling for delegate/subclass priority, layerWillDraw configuration, integer/fractional bounds and scales, CTM and rounded clip, alpha/pixels, zero bounds and captured-image lifetime. Build normally for native comparison, or add `-D POMLET_CALAYER_OWNED_CONTENTS` for Darling to check the owned public CGImage contents after clearing the layer and the minimum-pixel underflow case. Native Core Animation uses private contents objects; the native fixture never casts those to CGImage.

The old lifecycle/preparation provider fails with zero bitmap callbacks. Actual Word715 created an O2Image text tile after drawing and cleared its dirty flag; the complete editor screenshot remained mostly black, so this does not claim that document visuals are complete.
