# SwiftUI lazy vertical grid

`GridItem`, its fixed/flexible/adaptive size enum, and `LazyVGrid` provide genuine
Swift metadata and the SDK constructor interface. Grid items match the measured
x86_64 layouts: size enum 17 bytes, item 57 bytes with stride 64.

The native grid reuses collection identities, retained controller mounts, row
updates and removal. It lays out actual row-major columns, not a vertical stack.
Fixed tracks reserve their widths first; remaining tracks receive sequential
shares constrained by flexible minima/maxima. Adaptive tracks expand into as
many minimum-sized columns as fit, with maximum cell widths respected. Spacing
defaults to eight points. Final cell rectangles round their boundaries separately,
matching the native reference for fractional adaptive widths.

Each row uses its tallest measured cell. Grid items control horizontal and
vertical cell alignment; the grid controls the horizontal track-group alignment.
Cells receive column-width proposals through the existing representable
`sizeThatFits` contract. A nil response falls back to the mounted intrinsic frame,
bounded by its track width. Measurement retains the latest typed content, stable
coordinator and environment snapshot; it executes within that snapshot's scope.
The snapshot helper depends on native environment plumbing and is supplied as a
separate patch.

Section headers and footers span the available viewport width, independently of
the used column widths. They use the same spacing and existing section pinning
engine. Owned tests verify pinning follows an actual scroll viewport.

SDK and owned fixtures verify fixed, flexible, capped, overflowing minimum,
adaptive and mixed tracks; fractional boundary rounding; per-column alignment;
row heights and spacing; full-width section headers/footer; stable identity,
removal, latest-content measurement and ownership cleanup.

Viewport realization is currently eager: all cells are retained and mounted,
as in the existing native collection engine. Lazy offscreen realization remains
pending. Custom grid alignment guides, baseline policies and display-scale-aware
rounding beyond the current one-point native reference remain pending.
