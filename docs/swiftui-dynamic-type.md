# SwiftUI dynamic type range

`DynamicTypeSize` provides the SDK's twelve ordered cases, one-byte enum tags,
comparison, hashing, case enumeration, and accessibility-size classification.
`EnvironmentValues.dynamicTypeSize` maps bidirectionally to the existing
`sizeCategory` field; it adds no stored environment fields.

The generic `dynamicTypeSize(_:)` range API returns the measured SDK underlying
`ModifiedContent<Self, _EnvironmentKeyTransformModifier<DynamicTypeSize>>`.
Its retained transform clamps to the first and last supported sizes included by
`RangeExpression.contains`. Exclusive upper bounds and partial ranges select the
appropriate included cases. Empty ranges clamp to `xSmall`, matching native
SwiftUI. The opaque return descriptor is emitted by the compiler.

The current native host preserves and mounts the child through environment
modifiers. Environment transforms are retained but graph propagation and font
scaling remain pending; this feature does not claim those visual effects.

Owned and SDK fixtures verify all enum tags and pairwise comparisons, environment
mapping in both directions, every input case across closed, half-open, partial,
and empty ranges, direct typed transform invocation, child mounting and cleanup.
