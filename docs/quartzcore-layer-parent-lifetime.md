# CALayer child lifetime

A layer keeps its child array strongly, while each child's superlayer is an
unretained relationship. Destroying a parent clears that relationship and the
inherited context before releasing the child array. Replacing sublayers does the
same for removed children; retained and newly added entries stay attached.

Cleanup checks that the outgoing parent still owns the relationship, preserving
children already transferred elsewhere. Context cleanup uses the existing
_setContext path, including texture invalidation. No public ivar layout changes.

## Verification

`tools/build-layer-parent-lifetime-test OUTPUT` builds an untouched public SDK
client. A tracking-parent dealloc marker proves actual destruction; a surviving
owned child must then report superlayer nil. The control flushes Core Animation
transactions and drains an autorelease pool, since native release-time retention
is not a promise of immediate destruction. A separate replacement control checks
removed, retained, added and finally cleared entries.

Native controls pass. The previous Darling implementation reports actual dealloc
but leaves a stale superlayer pointer and fails; the corrected one passes. Existing distinct red/green
GL-context merge, texture ownership and context teardown regression also passes.
No transaction-retention policy, delegate lifecycle or layer rendering behavior
is changed by this fix.
