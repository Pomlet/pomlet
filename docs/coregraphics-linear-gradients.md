# CoreGraphics linear gradients

CGGradient constructors copy components and locations and retain the color space. Both grayscale and RGB color arrays are supported, including grayscale-to-RGB conversion. The axial shading callback interpolates straight color components and alpha, then Onyx2D converts and premultiplies them for compositing. Duplicate locations retain hard transitions. Unsupported color models and conversions return NULL rather than producing incorrect colors.

CGContextDrawLinearGradient delegates to the existing Onyx2D axial shading engine, preserving clipping, compositing and endpoint extension options. Translation and scale are covered by its regression; rotated and sheared span progression is corrected separately. The internal bridge is hidden from exported API. Gradient, function and shading ownership use the existing retained Objective-C/CoreFoundation conventions.

GradientPixels checks copied input ownership, retain/release, interior RGB pixels, endpoint options, clipping, translation/scale, alpha and both color constructors against native x86_64 macOS references. Native and Darling runs pass.

Radial drawing remains outside this change. Zero-length linear gradients are not equivalent: native Quartz without extension options draws a thin stripe, while the existing Onyx2D axial engine uses the end color for a degenerate axis. Color profile conversion beyond supported grayscale-to-RGB is incomplete.
