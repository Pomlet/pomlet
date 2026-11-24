# CoreGraphics CGSize compatibility

`CoreGraphicsRuntime.swift` provides the legacy `CGSize: Equatable` foreign-type
conformance required by Word's geometry `onChange` closures. Its descriptor is
`$sSo6CGSizeVSQ12CoreGraphicsMc`, emitted by the Swift compiler with the actual
witness implementation. Equality compares width and height numerically: signed
zeros compare equal, and a NaN in either component makes equality false.

The x86_64-only compile header declares the C `CGSize` ABI using two doubles.
The native SDK and replacement both import that struct as `__C.CGSize`, with
identical foreign metadata mangling, size 16, alignment 8, and field offsets 0
and 8. These headers prevent loading the SDK's existing overlay conformance
while compiling its replacement; they are never linked or installed. The
existing `CGFloat` provider is unaffected.

`tools/build-coregraphics-runtime` builds owned and untouched SDK clients.
Both exercise generic equality, optional equality, copying, signed zeros,
NaNs, and infinities. The SDK geometry `onChange` fixture verifies ordered old
and new values, equal-value suppression, and native root updates. SDK fixtures
run against Apple's provider and again with the replacement inserted.

Darling must insert this dylib before compatibility stubs. Remove the C stub
export for the same conformance descriptor when packaging it; C instructions
cannot serve as a Swift foreign conformance descriptor.
