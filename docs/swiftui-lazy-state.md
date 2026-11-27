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

Our `LazyState` evaluates its closure on the first read and caches the result.
A write before any read discards the closure without evaluating it. Like our
`State`, it has no view-graph storage: copies share a single value box.

`with-env {ORIEL_SWIFT_MODE: build-tests} { tools/build-swiftui-runtime OUTPUT LazyState-test }`
builds the fixture. It checks single lazy evaluation, shared copies, the
binding, and a write that skips evaluation. It passes in Darling.

Sources:

- <https://developer.apple.com/documentation/swiftui/state>
- <https://mjtsai.com/blog/2026/06/19/swiftui-in-appleos-27/>
