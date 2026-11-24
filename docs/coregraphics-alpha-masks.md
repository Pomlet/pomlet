# CoreGraphics alpha mask clipping

The Onyx bitmap renderer converts an image mask into device-space coverage and multiplies it with previous mask coverage. Rectangular/path clipping still constrains the viewport. Normal image alpha provides coverage; default grayscale image-mask samples provide inverse coverage. Graphics-state restoration rebuilds the previous clipping state.

`tests/coregraphics/AlphaMaskPixels.m` passes on native macOS and Darling. It verifies transparent/fractional/opaque pixels, translated masks intersected with a rectangle, successive mask multiplication, save/restore, and inverse grayscale image masks. Pixel coverage differs from native by at most one byte. The fixture uses nearest sampling explicitly; default bilinear sampling is implemented but its native comparison remains pending.

Invalid transforms, empty images, oversized dimensions, and allocation failures produce an empty clipping viewport. Custom image-mask decode arrays remain unsupported by the existing image implementation. View opacity, transparency-layer composition, and SwiftUI mask mounting have separate gates.
