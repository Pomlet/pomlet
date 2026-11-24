# NSObject generic equality

The ObjectiveC compatibility overlay declares NSObject's genuine Equatable conformance, in addition to its existing equality operator. The compiler emits the SDK-named conformance descriptor and witnesses; equality delegates to Objective-C isEqual, preserving overridden value equality and default object identity. Hashable is outside this change.

An ordinary static equality function is insufficient for generic clients: Array<Element: Equatable> uses the conformance witness. Darling previously resolved NSObject's conformance to a C stub and crashed when comparing NSView arrays. The new compiler-emitted descriptor fixes generic dispatch without synthetic witness aliases.

The SDK GenericEquality test covers NSObject and NSView identity, NSNumber and NSString value arrays, custom isEqual overrides, base-typed dispatch, empty arrays and unequal contents. The owned ObjectiveC-module test covers the underlying NSObject and custom override witnesses directly. It uses Darwin without Foundation/AppKit to avoid the circular ObjectiveC/Foundation module import; the raw underlying isEqual result is Int8, whereas the SDK overlay exposes Bool.

Native SDK, native candidate-injected SDK, native owned, Darling SDK and Darling owned probes pass. The candidate was injected per process, with the centrally installed provider unchanged during verification. The existing exact-integer and JSON equality regression test remains in the builder.
