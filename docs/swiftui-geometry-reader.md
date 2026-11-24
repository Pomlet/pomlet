# Retained GeometryReader layout

GeometryReader now mounts a typed NativeGeometryContent wrapper backed by its own
flipped container and retained controller. Its closure receives current container
bounds when content changes or allocated bounds resize. The same native child and
coordinator are updated when their type remains stable; environment snapshots are
preserved for callbacks outside the initial update scope.

Native SDK measurements establish ideal10x10, zero0x0, infinite dimensions and
finite offered dimensions; unspecified axes use10. The reader's reported size is
independent of its child's ideal dimensions. Its child is measured within allocated
bounds and placed at the container's top leading origin.

The previous eager HostingContent expansion evaluated the geometry closure once.
An owned pre-change fixture initialized640x480 and, after host resize580x672,
retained a child at(-30,96,640,480), reproducing Word's stale inner boundary.
The retained implementation passes proposal/resize cases including1064x810/943,
identity/coordinator reuse, unchanged-bounds deduplication, red-to-blue environment
updates, cleanup and closure ARC.

Reentrant updates are deferred once through a weak main-queue callback. Generation
checks prevent obsolete layout from overwriting current content. A newly created
mount is adopted when construction synchronously changes the reader's content;
the deferred refresh updates that mount instead of repeatedly recreating it.
A one-shot construction update previously produced created2/dismantled1, and now
produces created1/dismantled0 with the latest value before one final cleanup.

This scope updates geometry size. GeometryProxy's existing safe-area/coordinate
behavior is unchanged. App-declared minimum sizes are preserved, including Word's
1064x810 requirement; the reader does not clamp them to a tiled window.
Native callback counts/timing are not asserted: initial update can evaluate zero
bounds before its first allocation, then resize evaluates the actual bounds.
Actual Word deployment remains a separate runtime gate.
