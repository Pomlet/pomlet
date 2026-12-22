# Stack visibility priorities

With `detachesHiddenViews` enabled, visibility priority zero hides an arranged
view immediately through its public `setHidden:` method. Physical subviews and
logical gravity membership remain unchanged. The view appears in `detachedViews`
and retains its intrinsic constraints; generated rows give it two soft origin
relations while excluding it from the visible chain.

The getter reports zero for a hidden arranged view. A manual hide/show cycle
preserves its stored optional priority. Explicitly changing visibility to zero
clears that optional value, so a subsequent manual show restores priority 1000.
Setting a nonzero visibility priority shows a hidden arranged view, including
one hidden directly by the application. An unchanged effective priority is a
no-op; changing a priority on an already visible view does not call `setHidden:`.

The setter marks constraints pending. Its target guard skips its own private
hidden-state notification during this transition. Explicit application callback
invalidations and changes to other children are preserved. Target lifetime and
nested transitions require protection across
overridable callbacks.

`tools/build-constraint-update-test` builds the `StackVisibilityPriority`
fixture.

Native AppKit uses ordinary constraint rows for optional visibility priorities
when sufficient space is available. This is not proof of automatic detachment
under space pressure. With `detachesHiddenViews` disabled, native priority zero
physically removes the view while retaining logical membership; that transition
requires additional bookkeeping and remains explicitly unsupported here.

Pure fitting preserves geometry. Exact pending flags after generated-row
installation and frame traversal following a fitting query remain separate
integration work; passing visibility component tests does not prove working
resizing or input.
