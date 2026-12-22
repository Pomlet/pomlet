# NSTextStorage constructor compatibility

The concrete storage implements `initWithString:attributes:` through the existing
base string initializer so layout-manager machinery is initialized. It makes a
mutable string copy and seeds the range map with copied attributes. The one-arg
initializer delegates to that constructor with nil attributes.

`initWithAttributedString:` copies the string and every effective attribute run
without retaining mutable source dictionaries. Both selectors were absent from
the concrete storage's inherited implementation. Native probes verify that nil
strings raise `NSInvalidArgumentException`, while a nil attributed string creates
empty storage; the implementation preserves that distinction.

The SDK fixture `tests/appkit/TextStorageInitializers.m` verifies empty and Unicode strings, independent input
string/dictionary mutation, nil attributes, copied runs, attribute-value
ownership, editing notifications, and actual layout-manager/container integration.
Native SwiftUI/AppKit may normalize fallback fonts when reading Unicode
attributes, so the test verifies user-key coverage instead of assuming one raw
attribute run across the entire string.

Nonempty constructors use the existing genuine `setAttributedString` editing
batch after initializing empty backing storage and layout-manager machinery.
This reproduces native Will-then-Did notifications, mask attributes|characters,
range covering the full string, and change-in-length equal to its length. Empty
constructors emit none. Post-construction editing mask/change-in-length reset
to zero and edited range becomes `{NSNotFound, length}`, matching the native
reference. There is no existing bookkeeping reset method, so the helper resets
those three observed fields after the genuine editing batch.

The SDK fixture installs observers before construction and verifies counts,
ordering, callback mask/range/change-in-length, initialized callback contents,
and final bookkeeping for all three constructor variants, empty and nonempty.
Post-construction editing notifications and layout integration are tested.
