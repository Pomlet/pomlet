# Reusing immutable snapshot clipping

Word's resize samples repeatedly entered alpha-mask rasterization. A separate
trace recorded twelve consecutive calls with the same 640x480 image, rectangle,
transform, target surface and viewport. AppKit reconstructs clip phases for each
focused child, so phase identity alone prevented coverage reuse.

`O2SurfaceCreateImage` already copies pixel bytes into private immutable NSData.
It now marks those snapshots internally. The existing saved-clip cache can match
fresh phases by their complete values: phase type, copied path contents, or the
same immutable snapshot with the same rectangle and transform. Images with an
attached mask do not qualify for this additional matching. Other image providers
retain the previous identity-based behavior. Surface, dimensions, antialiasing,
interpolation checks, clip order and the existing bounded cache are preserved.
The marker helper is hidden; exported symbols, flags and dependencies are
unchanged on x86_64 and i386.

`ClipSnapshotReuse` checks rendered pixels against a freshly created snapshot
for each reference draw. It covers changed paint, rectangular crop, path/mask
order, translation, interpolation, antialiasing and repeated masks. The owned
variant instruments alpha reads: the baseline resamples identical fresh phases;
the candidate performs no new reads. It also preserves Darling's existing
behavior when external provider storage changes. That mutation check is owned
only, not a claim about native CoreGraphics provider mutation. Both final SDK
and owned variants pass.

Existing ClipRestorePixels, ClipRectangleTail and ClipBoundingBox gates pass,
including the owned coverage/surface checks. MaskPixelCenters, MaskSpanPixels
and MaskRowPixels produce identical baseline/candidate output: 4,978,688,
184,320 and 55,296 bytes respectively. A repeated snapshot-clipping benchmark
uses 0.507944 CPU seconds versus 1.454795 before, with identical pixel hash
`13538329278938767747`.

Word 16.113.4 loads the private candidate. During one comparable resize capture
sequence, it used 4.27 CPU seconds over 8.85 wall seconds; the prior provider used
8.36 over 8.75. This is an observation, not a sustained performance guarantee.
The candidate still produced a uniform popup capture at 5.02 seconds, between
colored captures. Resize presentation is not fixed.

Evidence, frozen objects, builds, gates and benchmark source:
`/tmp/pomlet-session-clip-snapshot822`. Live measurements are under
`/tmp/pomlet-session-scale-damage819/word-clip-snapshot822`. Provider SHA256:
`21f7043a655f3c71272a1464973af5b6d1539d9f40ebe6003a303fdb89e08b5f`.
Launcher: `/tmp/pomlet-word-doc-run-clip-snapshot822.sh`.
