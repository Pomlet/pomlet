# SwiftUI LazyState

Xcode 27's `@State()` macro stores a property's value in a
`LazyState<Value>`. Apple documents only the macro, so the type's public name is
known from its mangled symbols. Its behaviour comes from Apple's release notes:
the initial value is evaluated once, not again on each view re-initialisation.

Third-party reports of the expansion show these generated members:
`__name: LazyState<Value>`, an optional `_name: State<Value>`, and `$name: Binding<Value>`.
Apps built with it import these symbols:

- `init(wrappedValue: @autoclosure @escaping () -> Value)`
- the `wrappedValue` getter and setter, and the `projectedValue: Binding<Value>` getter
- the type's metadata, and the nested `Storage` enum's metadata and `value` case

Apps inline the type: it is frozen, starts with the `Storage` enum, and apps
write `.value(_)` into it themselves. Shipping apps also check at runtime that
`MemoryLayout<LazyState<Int>>.size == 24` and trap otherwise, so a
pointer-sized field follows the storage. Its role in Apple's type is unknown;
ours keeps it nil.

Our `LazyState` evaluates its closure on the first read and caches the result.
A write before any read discards the closure without evaluating it. A stored
`.value` reads back unchanged. Like our `State`, it has no view-graph storage:
copies share a single value box.

`with-env {POMLET_SWIFT_MODE: build-tests} { tools/build-swiftui-runtime OUTPUT LazyState-test }`
builds the fixture. It checks single lazy evaluation, shared copies, the
binding, a write that skips evaluation, a stored value, and the 24-byte size.
The last two checks need an extracted macOS SDK; a shipping app's runtime size
check passes with this layout.

Sources:

- <https://developer.apple.com/documentation/swiftui/state>
- <https://mjtsai.com/blog/2026/06/19/swiftui-in-appleos-27/>
