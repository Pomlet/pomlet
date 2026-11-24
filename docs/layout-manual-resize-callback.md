# Manual resizing during constraint layout

`ManualFrameCallback.m` is an unshown attached-window control. Constraint layout
assigns a nontranslating parent a width of 100. Its resize callback assigns its
manual child that size; the child autoresizes a descendant. A positional equation
enrolls this branch in the model. A required width minimum remains active on the
descendant, behind a fixed-size manual scope boundary.

Native x86_64 AppKit settles parent, host and descendant at 100 by 40, preserves
the content root at 60 by 40, and clears pending layout/update flags. The current
legacy provider matches it. The experimental frame traversal originally aborts
on this valid callback and leaves the root pending. Rebuilding its geometry
snapshot after this specific reference-frame change passes the same control;
that experimental traversal is not yet committed or ready for general use.

The Word trace reproduces the manual descendant change. It also encounters
separate constraint invalidations in ribbon and document callbacks. Passing this
control does not prove the ribbon, popup, resize presentation or editing works.
