# Reusing immutable snapshot clipping

Window resize samples repeatedly entered alpha-mask rasterization. A separate
trace recorded twelve consecutive calls with the same 640x480 image, rectangle,
transform, target surface and viewport. AppKit reconstructs clip phases for each
focused child, so phase identity alone prevented coverage reuse.

`O2SurfaceCreateImage` already copies pixel bytes into private immutable NSData.
It marks those snapshots internally. The existing saved-clip cache can match
fresh phases by their complete values: phase type, copied path contents, or the
same immutable snapshot with the same rectangle and transform. Images with an
attached mask do not qualify for this additional matching. Other image providers
retain the previous identity-based behavior. Surface, dimensions, antialiasing,
interpolation checks, clip order and the existing bounded cache are preserved.
The marker helper is hidden; exported symbols, flags and dependencies are
unchanged on x86_64 and i386.

`tests/coregraphics/ClipSnapshotReuse.m` checks rendered pixels against a freshly
created snapshot for each reference draw. It covers changed paint, rectangular
crop, path/mask order, translation, interpolation, antialiasing and repeated
masks. The owned variant instruments alpha reads: the previous implementation
resamples identical fresh phases; the current one performs no new reads. It also
preserves Darling's existing behavior when external provider storage changes.
That mutation check is owned only, not a claim about native CoreGraphics provider
mutation. Both SDK and owned variants pass.

Existing ClipRestorePixels, ClipRectangleTail and ClipBoundingBox gates
(`tools/build-coregraphics-clip-tests`) pass, including the owned
coverage/surface checks. MaskPixelCenters, MaskSpanPixels and MaskRowPixels
produce output identical to the previous implementation. A repeated
snapshot-clipping benchmark uses about a third of the previous CPU time with an
identical pixel hash.

This does not fix resize presentation: uniform intermediate frames can still
appear between colored ones.
