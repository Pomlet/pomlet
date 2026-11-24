# Global alpha and transparency groups

The bitmap renderer multiplies premultiplied source spans by graphics-state alpha for fills, strokes, images and group composition. Color alpha remains independent. A transparency layer renders without its parent's clipping coverage; the saved parent clip is applied once at composition. Full-device layer pixels are composited in device coordinates, preserving translated caller geometry and restoring its graphics state.

`tests/coregraphics/GlobalAlphaPixels.m` passes on native macOS and Darling. It verifies color alpha combined with global alpha in both setter orders, image opacity, repeated translucent drawing inside a group, a group inside a fractional image mask, translated groups, and preserved caller transform, clipping and alpha. The seven measured alpha values match the native reference exactly. These checks do not establish shadow-rendering equivalence.
