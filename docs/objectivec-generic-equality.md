# NSObject generic equality

The ObjectiveC compatibility overlay (`src/external/swift/overlays/ObjectiveC/ObjectiveC.swift`) declares NSObject's genuine Equatable conformance, in addition to its existing equality operator. The compiler emits the SDK-named conformance descriptor and witnesses; equality delegates to Objective-C isEqual, preserving overridden value equality and default object identity. Hashable is outside this change.

An ordinary static equality function is insufficient for generic clients: Array<Element: Equatable> uses the conformance witness. Darling previously resolved NSObject's conformance to a C stub and crashed when comparing NSView arrays. The new compiler-emitted descriptor fixes generic dispatch without synthetic witness aliases.

The SDK `tests/objectivec-sdk/GenericEquality.swift` test covers NSObject and NSView identity, NSNumber and NSString value arrays, custom isEqual overrides, base-typed dispatch, empty arrays and unequal contents. The raw underlying Objective-C isEqual result is Int8, whereas the SDK overlay exposes Bool.

The SDK test passes natively and in Darling. `tests/objectivec-sdk/Equality.swift` covers exact-integer and JSON equality.
