# Implicit groups at a hosting root

Native `NSHostingController` arranges standalone `ForEach`, `TupleView` and transparent group roots in a centered vertical stack with the default spacing of eight points. Three fixed 80-by-20 rows therefore measure 80-by-76. An explicit `VStack(spacing: 0)` measures 80-by-60.

The hosting root now selects the existing `NativeVerticalStackContent` implementation when its value supplies `NativeStackChildren`. The root-layout context follows an ordinary custom view's `body`. Existing stack children provide stable keys, and the existing controller supplies measurement, centering, spacing and keyed updates.

The context defaults to false for other callers. Explicit native representables and stack containers retain their policies. `NativeCollectionContent` and its controller remain in place for non-root callers. This avoids changing the tuple path used by `ZStack` or globally assigning vertical layout to every tuple.

## Scope

The fixture verifies direct ForEach/Group/Tuple roots, custom-body descent, nested groups, AnyView around a group, explicit horizontal and vertical stacks, and a ZStack containing one fixed row and an empty child. It verifies geometry, key reuse, removal and controller release. It does not claim that general multi-child ZStack rendering is implemented.

The root context intentionally stops when entering an opaque hosted modifier or wrapper. For example, frame or padding around a group can still use the older non-root collection path. Specialized namespace/timeline wrappers may also establish their own child context. This change does not correct every group-hosting context.

Word775's actual popup already had a 1049-by-1834 scroll document behind a 1049-by-827 viewport. That valid scrolling geometry does not prove that the independent collection/root-layout gap caused its clipped marketing cards. No actual popup improvement, editing or saving is claimed by the primitive tests.

## Verification

The native SDK oracle reports identical 80-by-76 size and row frames for standalone ForEach, Group/ForEach and Group/tuple roots. Its explicit zero-spacing stack measures 80-by-60. The unchanged managed SDK fixture passed on native macOS, including direct roots, custom-body descent, AnyView, key updates and lifetime assertions.

The previous provider reports 10-by-10 ideal size and 300-by-180 offered size for the same ForEach root, with stretched rows and zero spacing; a standalone tuple renders only its first row. The unchanged managed fixture fails at that first measurement assertion. The candidate passes the unchanged fixture on Darling; combined-provider regression results are recorded below.

Build the public SDK fixture with:

```nu
./tools/build-implicit-root-group-test /tmp/pomlet-implicit-root-groups
```

Provider promotion and the actual Word workflow remain separate gates.

The candidate provider (a1597bab) passes the unchanged managed public SDK
fixture on Darling. All 3,807 previous export names and flags are retained.
The same fixture also passes with the independently verified masked-event
AppKit candidate; hosting sizing, hosting-root orientation/strict bitmap, and
content-shape group geometry/identity regressions pass unchanged with that
combination. The previous 14e4223d provider fails ideal root measurement and
row geometry. These controls do not prove an improvement to Word's popup; its
observed 1,834-pixel document behind an 827-pixel viewport is valid scrolling
geometry, separate from this hosting-root contract.


## Actual Word776 checkpoint

The combined AppKit 8389ea80 and SwiftUI helper a1597bab providers are loaded
by the live Word process. The owned document remains unchanged and displays
its upright paragraph. The document and popup are mapped in workspace `pomlet`;
this does not establish complete rendering or an editable document.

A bounded popup snapshot initially found 32 wheel events queued and the inner
clip origin at y=18. A later snapshot found an empty queue and y=114, exactly
96 pixels of movement for 32 ticks. The intervening polling trace requested
mask 0xffffffff with dequeue enabled. This establishes eventual wheel
handling, while the observed delay still needs timing evidence. It does not
justify changing the event mask or scroll handler.

The popup still has oversized or clipped content, and the document ribbon is
incomplete. Editing, saving and reopening remain unverified. Current evidence
is retained under `/tmp/pomlet-session-word776-root-layout/`,
`/tmp/pomlet-session-word776-event-poll/` and
`/tmp/pomlet-session-word776-live/`; provider hashes and the unchanged document
hash are in `/tmp/pomlet-word776-deployment.json`.
