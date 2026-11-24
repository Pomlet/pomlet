# Bitmap clip bounding boxes

`CGContextGetClipBoundingBox` on bitmap surfaces now intersects the drawable
surface with the stored clip phases before converting the result to the current
user coordinate space. Path phases already store device coordinates. Image-mask
rectangles use their creation transform, including when the current CTM changes.
The query does not mutate or realize raster clipping.

The unchanged SDK client `tests/coregraphics/ClipBoundingBox.m` creates a 32×32
bitmap without opening a window. The previous provider passed initial bounds but
failed its first rectangular clip: actual `(0,0,32,32)`, expected `(4,5,8,9)`.
The candidate passes rectangular clipping, translated/scaled current coordinates,
nested save/restore, a full-coverage image mask and its creation transform,
surface intersection, even-odd rectangular paths and disjoint empty clips.
These are actual Darling runs of a client compiled against Apple's SDK.
Native macOS execution was not performed for this change.

This is a bounded repair. Intersections of arbitrary curved or rotated path
bounding boxes can enclose more than the exact clipping region. Mask samples
are not scanned for tighter coverage. Contexts without a surface retain the
existing graphics-state fallback, which remains unimplemented.

`tools/build-coregraphics-clip-tests` includes this SDK control. Use the existing
Darwin compiler environment and run Linux-built executables separately in
Darling; the builder neither deploys providers nor opens Word.
