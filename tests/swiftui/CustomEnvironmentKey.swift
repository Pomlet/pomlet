import SwiftUI
import AppKit

// An application's own EnvironmentKey, exposed through its own EnvironmentValues property, can be written
// with environment(_:_:) and transformEnvironment(_:transform:) and read back by @Environment below it.
private struct ProxyKey: EnvironmentKey {
    static let defaultValue: ScrollViewProxy? = nil
}

private struct CountKey: EnvironmentKey {
    static let defaultValue = 1
}

private extension EnvironmentValues {
    var proxy: ScrollViewProxy? {
        get { self[ProxyKey.self] }
        set { self[ProxyKey.self] = newValue }
    }

    var count: Int {
        get { self[CountKey.self] }
        set { self[CountKey.self] = newValue }
    }
}

private struct Reader: View {
    @Environment(\.proxy) private var proxy
    @Environment(\.count) private var count

    var body: some View {
        Text(verbatim: "\(proxy == nil ? "none" : "proxy") \(count)")
    }
}

@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private func shown<V: View>(_ root: V) -> [String] {
    let host = NSHostingController(rootView: root)
    host.view.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
    host.view.layoutSubtreeIfNeeded()
    return views(NSTextField.self, in: host.view).map(\.stringValue)
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared

        var environment = EnvironmentValues()
        precondition(environment.proxy == nil && environment.count == 1)
        environment.count = 4
        precondition(environment.count == 4)

        precondition(shown(Reader()) == ["none 1"])
        precondition(shown(Reader().environment(\.count, 3)) == ["none 3"])
        precondition(shown(Reader().environment(\.proxy, nil).environment(\.count, 2)) == ["none 2"])
        precondition(shown(Reader().transformEnvironment(\.count) { $0 += 5 }) == ["none 6"])
        precondition(shown(ScrollViewReader { proxy in Reader().environment(\.proxy, proxy) }) == ["proxy 1"])
        print("custom EnvironmentKey writes and reads: PASS")
    }
}
