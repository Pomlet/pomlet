# NSObject equality in the Swift Objective-C overlay

This provider implements the SDK's `NSObject.==` operator by forwarding to
`isEqual:`. Compile it with `tools/build-objectivec-runtime` on macOS. The
ObjectiveC module imports its underlying Clang module, so Swift generates the
exact public operator symbol without aliases or replacement NSObject metadata.
Underlying Objective-C BOOL is exposed as Int8 in this compilation mode and is
converted by comparison with zero.

Load `libOrielObjectiveCEquality.dylib` before generated stub libraries. Previously
the operator resolved to a void stub: Objective-C numeric equality succeeded,
Swift equality returned false, and Foundation's exact integer/JSON conversions
rejected valid numbers. Darling SDK probes 516–518 pass value and identity
equality, exact conversion, integer JSON roundtrips and Combine Demand/Completion
Codable roundtrips. Native SDK and inserted-provider tests also pass.

This supplies equality only; other Objective-C overlay APIs remain separate work.
