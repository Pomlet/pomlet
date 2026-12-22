# Implicit groups at a hosting root

Native `NSHostingController` arranges standalone `ForEach`, `TupleView` and transparent group roots in a centered vertical stack with the default spacing of eight points. Three fixed 80-by-20 rows therefore measure 80-by-76. An explicit `VStack(spacing: 0)` measures 80-by-60.

The hosting root now selects the existing `NativeVerticalStackContent` implementation when its value supplies `NativeStackChildren`. The root-layout context follows an ordinary custom view's `body`. Existing stack children provide stable keys, and the existing controller supplies measurement, centering, spacing and keyed updates.

The context defaults to false for other callers. Explicit native representables and stack containers retain their policies. `NativeCollectionContent` and its controller remain in place for non-root callers. This avoids changing the tuple path used by `ZStack` or globally assigning vertical layout to every tuple.

## Scope

The fixture verifies direct ForEach/Group/Tuple roots, custom-body descent, nested groups, AnyView around a group, explicit horizontal and vertical stacks, and a ZStack containing one fixed row and an empty child. It verifies geometry, key reuse, removal and controller release. It does not claim that general multi-child ZStack rendering is implemented.

The root context intentionally stops when entering an opaque hosted modifier or wrapper. For example, frame or padding around a group can still use the older non-root collection path. Specialized namespace/timeline wrappers may also establish their own child context. This change does not correct every group-hosting context.

## Verification

The native SDK oracle reports identical 80-by-76 size and row frames for standalone ForEach, Group/ForEach and Group/tuple roots. Its explicit zero-spacing stack measures 80-by-60. The unchanged managed SDK fixture passed on native macOS, including direct roots, custom-body descent, AnyView, key updates and lifetime assertions.

The previous provider reports 10-by-10 ideal size and 300-by-180 offered size for the same ForEach root, with stretched rows and zero spacing; a standalone tuple renders only its first row. The managed fixture fails at that first measurement assertion on the previous provider and passes with this change on Darling.

Build the public SDK fixture with:

```nu
./tools/build-implicit-root-group-test OUTPUT
```

The hosting sizing, hosting-root orientation/bitmap and content-shape group
geometry/identity fixtures also pass with this change.
