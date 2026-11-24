# AppKit layer updates

Views opting into `wantsUpdateLayer` receive a backing layer and `updateLayer`
instead of `drawRect:` during screen and bitmap display. Automatic backing preserves
`wantsLayer == NO`. The CPU layer compositor paints into the existing graphics
context; these views do not create an OpenGL subwindow.

NSView still traverses its child views, including children overflowing a
zero-height view with clipping disabled. Their backing layers are detached from
the software parent to avoid painting the same children twice. Layer opacity is
applied once to the view subtree, preserving custom opacity and overlapping pixels.

`tools/build-view-update-layer-tests OUTPUT` builds the native SDK fixture. Ten
cases pass on macOS 26.3.1 and Darling x86_64: automatic and explicit backing,
zero-height backgrounds, alpha set before and after backing creation, custom layer
opacity, mixed view descendants, and a previously attached child layer.
Eight combinations also verify that overriding layer opacity can make a view
visible after its view alpha was set to zero, matching native AppKit.

Word 16.113.4's CUIColorView opts into this path. Its legacy drawRect fills the
whole incoming dirty rectangle, whereas updateLayer sets a background bounded by
the layer. A zero-height instance previously overwrote an already drawn popup with
opaque gray. A live candidate capture after resize now retains text and blue
content. This does not establish correct layout, input, or all resize presentation.

An explicitly layer-backed ordinary parent still uses the existing GL path; its
onscreen ordering with software-rendered update-layer children needs verification.
Custom focus overrides targeting a different graphics context do not share the
window's subtree opacity group. Layer compositor limits also apply; see
[CPU layer rendering](calayer-cpu-rendering.md).
