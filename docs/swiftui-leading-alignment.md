# Native leading alignment guides

Vertical native collections with `.leading` alignment evaluate retained alignment
callbacks using each row's placed width and height, then align rows to the maximum
leading guide. Each row's horizontal origin is the shared anchor minus its own
explicit leading guide. Rows without an explicit guide use zero.

Nested modifier records retain their own callbacks and evaluate in registration
order, making preceding explicit values available through `ViewDimensions`.
Updates replace records at their existing position; independent nested updates
and removal preserve the precedence of the remaining wrappers. Records are
removed during teardown. Leading layout
reevaluates dimensions after available width changes, preserving the existing
native width-clamping and vertical stacking policy.

The native reference fixture measures a forty-point row with guide `width / 2`
and a twenty-point row with the default guide. Their horizontal origins differ
by twenty points and their vertical origins by twenty points. The owned fixture
checks the same relation and sizes, plus callback cleanup. A narrow owned test
accesses declared private storage to verify noncommutative nested callbacks,
independent middle/outer updates, and removal ordering.

Center/trailing alignment policies, vertical guides inside horizontal stacks,
custom alignment identifiers, and baseline guides remain pending. Z-index
compositing is unaffected.
