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

`tests/appkit/AttributedNilAttributes.m` is a native SDK fixture that checks
partial clears and surrounding runs, zero and empty ranges, full clears through
public CoreFoundation, unchanged string contents, and retained attribute owners
released exactly once when removed. `tests/appkit/AttributedForeignDispatch.m`
uses a real NSTextStorage subclass to verify direct Objective-C nil clearing,
public CF nil and nonnil clearing, nonnil merging, unchanged characters and
preservation outside the selected range. The previous implementation added the
new key while incorrectly retaining the old key. `tests/appkit/TextStorageInitializers.m`
remains unchanged, including all copy, notifications, layout integration and
owner lifetime assertions.
