# CGFloat runtime

Build `tools/build-cgfloat-runtime` on macOS to produce the separate
`libOrielCGFloat.dylib` provider and run owned, native SDK and inserted SDK tests.
It retains the existing CoreGraphics-mangled frozen eight-byte `native: Double`
storage and initializer/getter/setter exports, preserving the loader arrangement.

The provider supplies genuine compiler-generated Comparable, Equatable and
SignedNumeric conformances with their required Numeric, AdditiveArithmetic and
integer-literal dependencies. Native SDK verification establishes that Magnitude
is CGFloat and IntegerLiteralType is Int. Arithmetic, exact integer conversion
and magnitude use Double; explicit Double comparison methods avoid implicit
CGFloat conversion selecting its own operators recursively.

The previous provider supplied only struct metadata and storage accessors. An
untouched SDK probe in Darling crashed before Numeric.Magnitude metadata resolved.
The new provider passes the same probe when inserted first from an isolated test
path, without replacing central runtime libraries during diagnosis. Tests cover
layout, associated magnitude metadata, generic/direct abs, arithmetic/negation,
exact integer limits, positive-zero magnitude and NaN equality.

This is a scoped conformance implementation. BinaryFloatingPoint, Strideable,
Codable, floating literals and additional CGFloat APIs remain pending; passing
these tests does not establish the complete CGFloat overlay contract.
