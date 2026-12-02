# Mask image reuse during display

AppKit's ordinary NSView drawing traversal shares a private pass token between
framework-scheduled descendants that inherit public display dispatch. Custom
overrides keep public dispatch and receive separate scopes, including reentry
before super. Explicit-context and unrelated public drawing start nested fresh
passes. Scope restoration uses @finally; NSWindow behavior is unchanged.

SwiftUI opts in only direct built-in Rectangle, RoundedRectangle, Capsule and
UnevenRoundedRectangle leaves without children or a backing layer. Literal Color
and literal-gradient paints are immutable. Runtime-created system foreground,
hierarchical and background paints resolve an owned CGColor once per request in
the normal bitmap drawing context. A miss draws with that same snapshot; a hit
still creates the context for correct color resolution but skips shape clipping,
fill and image creation. Arbitrary native colors, custom shapes/styles and
unknown subtrees retain ordinary rendering and callback order.

Reuse requires the same weak pass identity, drawing revision, exact mask/container
geometry, rotations, clipping flag, hidden/alpha state, scale and system color.
Path/paint/fill updates increment revision even while already dirty. Replacement
and teardown clear the result. No cross-pass reuse or tree-retaining cache exists.
The conservative pass budget admits 64 results and 32 MiB, checked using actual image
row bytes times height. Exhaustion renders normally. This bounds reuse, not all
existing last-image retention. Source-image reuse does not eliminate every device
mask-coverage rebuild.

The private typed CGColorEqualToColor bridge calls the implemented CoreGraphics C
API. The pinned SDK marks that name unavailable to Swift, while its recommended
CGColor== operator currently traps on a generated CF Equatable witness descriptor
in Darling. No conformance, metadata or backend equality implementation is added.
Native and Darling C controls establish distinct-equal and differing alpha/color/
space semantics. This separate SDK operator compatibility gap remains open.

Darling's public NSView rotation setters remain unsupported and unchanged getters
permit reuse. The native owned control exercises real setter invalidation; no
production rotation implementation is included.

## Verification

`POMLET_SWIFT_MODE=build-tests tools/build-swiftui-runtime <output-dylib>` builds
MaskReuse-test and MaskPixels-sdk-test with the existing probes. The owned probe
checks 12 requests produce one raster image, identical nonvacuous pixels, next-pass
rerender, updates/geometry/budgets, nesting/reentry, system palette changes,
resolution context restoration, custom callback ordering and released controllers.

`POMLET_SWIFT_MODE=build-tests tools/build-mask-display-tests <output-directory>`
builds the private Darling traversal control and the genuine native system-color
context control. Native verify mode runs the latter without Darling hooks. The
traversal control covers inherited dispatch, override-before-super reentry,
nested public drawing, fresh explicit passes and exception scope cleanup.

Native public mask output contains both visible content and transparent corners;
Darling's same 48 x 40 SDK control checks those properties. Cross-platform antialias
pixels are not claimed identical.

Word 16.113.26091740 run 764 recorded 124 hits and four misses in the bounded
128-record trace, all eligible UnevenRoundedRectangle/ForegroundStyle masks.
Its startup dialog rendered text and white/blue regions after previously remaining
uniform gray. The main document remained blank; readable document content and
editing are still unverified. This demonstrates reuse in Word without proving
that drawing is responsive or that device mask coverage work is eliminated.

Optional `POMLET_SWIFTUI_TRACE_MASKS=1` prints at most 128 attached-provider records
with hit/miss/uncached/budget, shape/style type, revision and geometry. It records
no glyph or document values.
