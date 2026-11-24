# PNG-backed ICNS representations

The ICNS decoder now dispatches recognized PNG-backed icon chunks through the
existing Onyx2D image-source factory. Each private representation owns its image
and DPI together; public properties expose pixel dimensions and 72/144 DPI.
NSBitmapImageRep therefore preserves Retina logical sizes without an ICNS ivar
layout change or an ImageIO dependency cycle.

Supported PNG chunks: icp4, icp5, icp6, ic07, ic08, ic09, ic10, ic11, ic12, ic13,
ic14, and ic04/ic05 when their payload actually has PNG encoding. Legacy RGB
and masks retain their existing path. Container/chunk/embedded PNG framing is
bounded; incomplete legacy RLE packets are discarded instead of reading beyond
payloads. Declared container length limits parsing, including trailing data.

## Evidence

The untouched SDK fixture runs on native macOS and Darling. Eleven generated
PNG controls assert pixel sizes, red/transparent pixels, DPI and NSBitmapImageRep
logical sizes. Native PASS; original Darling fails the first representation
count with exit 21; the isolated candidate passes all controls. Strict malformed
fixtures assert target rejection of short containers, overflowing/underflowing
chunk lengths, unknown chunks, truncated PNG and truncated RLE, including header-only and exact red/red+green
channel boundaries. Native is more
permissive for PNG missing IEND, so strict rejection is a separate target policy.
A combined stream verifies every available PNG representation remains retained.

ActualIcons.swift exercises installed Word WXBN/W8BN/TEXT resources without
logging text content. WXBN and W8BN each decode eight genuine PNG representations
including alpha (32 through 1024 pixels); NSImage reports 512 logical points.
TEXT retains exactly the original three representations and identical visible,
transparent and aggregate channel counts. Native includes additional ARGB and
legacy indexed representations, and orders images differently. Exact count/order
parity is not claimed. Existing PNG partial-alpha rounding differs slightly from
native; this feature does not change the shared PNG decoder.

ARGB and JPEG2000 decoding remain unsupported. No placeholder pixels or icon
substitutions are supplied. Tests generate their own PNG/ICNS controls using
Python's standard zlib; proprietary Word resources are not committed.

## Reproduction

Generate controls with `python tests/imageio/icns/generate.py OUTPUT_DIRECTORY`.
Compile the SDK fixtures with `tools/darwin-swiftc -parse-as-library tests/imageio/icns/ICNS.swift -o ICNS` and the corresponding ActualIcons.swift.
Run ICNS with the generated directory. On Darling set ORIEL_ICNS_STRICT=1 and
stage the candidate Onyx2D.framework under a process-private DYLD_FRAMEWORK_PATH.
Run ActualIcons with paths to real ICNS resources; compare TEXT output against
the original framework. Use the project's existing owned prefix and providers.

The isolated cached backend build replaces only O2ImageSource_ICNS.m.o among 91
objects. Preserve all other 90 object hashes and current exports. Its build is
serialized by /tmp/oriel-word-compat-build.lock and capped at two CPUs and 3 GiB
memory plus swap. Neither central libraries nor the repository are modified by
these gates.

Revision2 also proves the prior PNG candidate fails header-only RLE rejection
(exit21), while the corrected candidate passes every channel-boundary fixture.
The original frozen package remains unchanged in the parent scratch directory.
