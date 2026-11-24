# Localized Button titles

Button<Text>.init(LocalizedStringKey, action:) matches the native nonisolated, preconcurrency API and retains its MainActor callback. It resolves labels through the existing Text key initializer and uses the normal hosted button controller. Callbacks are delivered by the existing MainActor AppKit controller. Existing Button storage uses a plain closure, so Swift 5 compilation reports actor erasure at this forwarding boundary; full Swift 6 storage isolation is pending. Literal titles select this overload; StringProtocol titles retain their existing overload.

Owned and SDK probes cover typed keys, literal overload selection, metadata, copies, visible hosted labels, real NSButton click dispatch and callback ARC. Native offscreen SwiftUI exposes no two NSButton descendants; its constructor/copy/ARC oracle does not claim native dispatch parity. The Darling SDK branch requires both controls and counter 11 after performClick.
