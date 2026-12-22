# Accessibility focus storage compatibility

AccessibilityFocusState reproduces the SDK's frozen fields in order:
technologies: AccessibilityTechnologies?, value: Value, location: AnyLocation<Value>?,
resetValue: Value. Nested Binding contains only the existing SwiftUI.Binding<Value>.

A missing location returns the stored value and ignores direct/projected writes,
matching native unmounted behavior. A location forwards getters/setters and projected
binding operations. The native accessibility focus graph, registration and system
focus events remain pending; no focus events are fabricated.

AccessibilityTechnologies has private UInt16 storage and genuine SetAlgebra conformance,
with voiceOver and switchControl constants. Its native observed compound-member
semantics are preserved: insert returns the resulting union as memberAfterInsert;
remove returns the resulting difference; update forms the intersection and returns
nil for an empty result. No public RawRepresentable or OptionSet API is added.

The focused ABI regression uses -Xfrontend -disable-access-control to populate value
and resetValue through their declared frozen fields and verify ARC ownership of
reference values across copies. This changes compiler access checking only; it does
not modify SDK files, reinterpret storage or replace metadata. The flag is limited
to this fixture in both owned and SDK builder loops.

Verified native/owned sizes: technologies 2 bytes/alignment 2; Bool wrapper size 17,
stride 24; Optional<String> wrapper size/stride 48; nested Bool binding size 17,
stride 24. Native SDK and owned tests pass on macOS; the Darling SDK run passes the
layout, full set table, unmounted writes, strong ownership and custom View.Body
hosting tests.

With the genuine metadata, a client View struct that stores an
AccessibilityFocusState completes its metadata with real field offsets instead of
the previous incomplete zero offsets.
