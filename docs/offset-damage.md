# Offset layout damage

Word's native redraw trace found offset controllers requesting a full child
redraw on timeline updates. `NativeOffsetController.layoutContent` did so even
when both the child frame and bounds were unchanged.

It now requests geometry damage only when those rectangles change. The parent
is also marked dirty on movement so the old position can be erased. Child content
updates keep ownership of their own display requests; this does not clear
existing damage or skip controller updates.

The shared public/owned `OffsetEffect` fixture includes an otherwise clean native
view. The old runtime fails an identical-offset update. The candidate keeps the
child and its offset container clean, marks both on movement, and preserves
content-driven invalidation and view identity. Existing positive, negative and
zero offset controls pass as well.

The unchanged SDK binary was used for the initial baseline/candidate comparison;
the final fixture adds a parent-damage assertion and also passes. The production
provider has no added or removed exports relative to the previous live provider.
It builds offline in 10.83 seconds using the existing container/SwiftPM cache,
with Debug compilation, two CPU cores and 3 GiB build memory.

Evidence and artifacts: `/tmp/pomlet-session-redraw814`. Private Word launcher:
`/tmp/pomlet-word-doc-run-offset814.sh`. This regression establishes damage behavior;
it does not prove that Word's active animations become idle or that resize black
frames are fixed.

Word 16.113.4 launches with the candidate in `pomlet`. A transient startup sample
was approximately 8% of a core, but a later sample with the upgrade-plan popup
mapped again reached approximately 99%. No sustained Word CPU reduction is
established. The source trace also shows each child focus reconstructing all
ancestor mask clips; the existing saved-clip cache compares phase identities,
whereas these focus calls create new phases. Reusing clipping across focused
children requires a separate correctness review, including mutable mask sources,
public focus overrides, clip order and transform changes.
