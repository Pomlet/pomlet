# ShapeStyle background

`View.background(_:ignoresSafeAreaEdges:)` constructs a genuine
`_BackgroundStyleModifier`. Its hosted bridge uses the existing background layer
controller and ShapeStyle environment resolution. The foreground determines
measurement; the style paints behind it. The legacy View/alignment overload has
the pinned SDK's `@_disfavoredOverload` annotation so Color selects ShapeStyle.

The SDK nested VStack/HStack → background → mask → shadow fixture previously
called an empty compatibility export. Its indirect Swift result was uninitialized,
and the next mask copy retained invalid storage. The genuine implementation
repairs that constructor; it does not establish a TupleView layout mismatch.

The hosted model currently reports zero safe-area insets. Requested edge flags
are retained; nonzero safe-area extension remains unsupported by the hosting
model. Repaint/reflow behavior is a separate workflow.

`with-env {POMLET_SWIFT_MODE: build-tests} { tools/build-swiftui-runtime OUTPUT }` builds
`BackgroundStyleValues-sdk-test` (`tests/swiftui-sdk/BackgroundStyleValues.swift`)
and `BackgroundStyle-test` (`tests/swiftui/BackgroundStyle.swift`). The SDK value test
constructs/copies the full nested composition without an application or window,
checks explicit edge flags and reference cleanup. The owned test checks solid,
gradient and environment paint, foreground order, proposal forwarding,
controller identity and dismantling using an offscreen bitmap.
