# Clearing attributed string attributes

The public CoreFoundation setter accepts a NULL replacement when clearing all
attributes in the selected range. Objective-C `setAttributes:nil range:` reaches
that same operation through `__NSCFAttributedString`.

The run-array implementation requires a real dictionary. The setter now creates
an owned empty CFDictionary for NULL clear operations, inserts it using existing
run splitting/merging and retain handling, then releases the temporary ownership.
For foreign Objective-C attributed strings, the flag now selects `setAttributes:`
when clearing and `addAttributes:` when merging. Dispatch preserves the Objective-C
setter's accepted nil-clear behavior; normalization applies only to CF-owned data.
CF-owned nonnull replacements and merge operations retain their existing behavior.

The native SDK fixture checks partial clears and surrounding runs, zero and empty
ranges, full clears through public CoreFoundation, unchanged string contents,
and retained attribute owners released exactly once when removed. The foreign dispatch fixture uses a real NSTextStorage subclass to verify direct
Objective-C nil clearing, public CF nil and nonnil clearing, nonnil merging,
unchanged characters and preservation outside the selected range. Before the
correction, the target added the new key while incorrectly retaining the old key.
The original NSTextStorage constructor fixture remains unchanged, including all copy,
notifications, layout integration and owner lifetime assertions.

The candidate is based on the pinned CoreFoundation ancestor a364. Its setter
source is identical to the working child b457; unrelated child history and source
are preserved. This patch is independent of the finite run-loop deadline fix.
