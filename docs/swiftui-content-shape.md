# Content shapes

The frozen _ContentShapeModifier stores its shape followed by eoFill. The kind-specific modifier additionally stores ContentShapeKinds, a nonfrozen Int-backed OptionSet. The original contentShape API selects interaction; the kind overload retains the supplied flags. Native measured bits are interaction1, dragPreview2, contextMenuPreview4, hoverEffect8, focusEffect16 and accessibility64. The context-menu and hover API availability follows macOS SDK restrictions.

Interaction shapes wrap the retained native child in a container whose hitTest converts the parent-coordinate point into local coordinates and uses the genuine CoreGraphics path containment implementation. Even-odd versus nonzero winding is preserved. Outside-shape hits return nil; inside hits retain normal child dispatch. Updating the shape preserves the mounted child's identity. Dismantling releases the child and shape closure.

The container supplies no clipping or drawing hooks. The owned test renders the child into an offscreen bitmap and verifies that rounded corners rejected by hit-testing remain visibly opaque. It also checks rectangle/rounded/uneven geometry, ring holes, noninteraction flags, translated and flipped parents, nonzero bounds, hidden views, child updates/dismantling and captured shape ownership. The SDK test checks native layouts, flags, copies, shape ownership and both opaque-return APIs with hosting updates. Native SDK and isolated HEAD-owned probes pass.

Drag previews, context menus, hover, focus and accessibility flags are retained, but their separate event/rendering backends are not implemented by this change. This does not establish gesture delivery or a usable Word document.
