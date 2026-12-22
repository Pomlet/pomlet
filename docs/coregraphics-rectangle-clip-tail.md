# Rectangle clip tails

The builtin Onyx2D context reuses its realized coverage when the surface identity,
dimensions, antialias settings and interpolation quality match, the ordered clip
phases share an identical prefix, and both remaining tails contain only paths
recognized by the existing `O2PathIsRect` predicate. Such paths change only the
viewport. The desired viewport is rebuilt using the existing integral bounding
box intersections; coverage and the immutable phase snapshot stay owned.

Changing a rectangle before a mask or nonrectangular path requires full replay.
Changed masks, rotated nonrectangular paths, rendering flags, resize and device
clip resets retain that fallback. There is no cross-context coverage cache or
additional coverage snapshot stack.

## Verification

`tools/build-coregraphics-clip-tests OUTPUT` builds both existing restore controls
and `ClipRectangleTail` SDK/owned fixtures. The shared Darwin compiler environment
selects the Linux compiler, SDK and linker. On macOS `POMLET_SWIFT_MODE=verify`
runs only the genuine SDK controls; the owned subclass runs only in Darling.
`POMLET_ONYX_RUNTIME` selects the owned link input. Darling deployment is separate.

Eight nested rectangle save/draw/restore rounds previously replaced coverage 16
times; they now replace it zero times. Every colored child, nested child and
restored parent draw matches a separate owned context forced through full replay.
The resulting nonempty image retains transparent background and ink beyond the
child rectangle. Pixel checksums match the previous provider. Both public SDK controls
also run offscreen on macOS; font/backend-independent native pixel parity is not
claimed. Fallback tests cover nonrectangular and rotated tails, new mask phases,
AA and quality changes, interpolation, same-size resize, device reset and a changed
rectangle preceding a mask. The original `ClipRestorePixels` regression remains.

The optimization targets mask reconstruction when nested descendant views each
clip to a rectangle with `CGContextClipToRect` inside a masked ancestor.
