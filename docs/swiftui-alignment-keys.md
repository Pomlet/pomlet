# SwiftUI standard alignment keys

The frozen horizontal and vertical alignment types store the SDK's `AlignmentKey`
field rather than `UInt`. This preserves their eight-byte ABI and emits the
correct typed getter symbols. The provider uses horizontal leading/center/trailing
keys 2/4/6, vertical top/center/bottom 9/11/13, and first/last text baseline 15/17.

Native SwiftUI assigns these identities in process registration order: a
horizontal-first reference produces those values, while a baseline-first process
produces different values for the same standards. They are process-local keys,
not stable serialized ABI constants. Callers obtain them through the standard
getters and compare the resulting identities.

Owned and SDK fixtures verify storage, copied values, comparison, hashing and
typed key access. Key comparison uses descending numeric order, matching the
native pairwise reference. Custom alignment identifiers remain unimplemented.
Baseline layout fallback for plain AppKit representables is implemented by the
horizontal stack; text/font baseline propagation is separate work.
