import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
private struct EnabledView: View {
    @Environment(\.isEnabled) var enabled
    var body: Color { enabled ? Color.blue : Color.red }
}
@main private struct Probe {
    static func bodyType<V: View>(_: V.Type) -> Any.Type { V.Body.self }
    @MainActor static func main() {
        fputs("ENABLED ENTER\n", stderr)
        _ = NSApplication.shared
        var environment = EnvironmentValues()
        precondition(environment.isEnabled)
        let copied = environment
        let path = \EnvironmentValues.isEnabled
        environment[keyPath: path] = false
        precondition(copied.isEnabled && !environment.isEnabled)
        var second = environment
        second.isEnabled = true
        precondition(second.isEnabled && !environment.isEnabled)
        let property = Environment<Bool>(path)
        let copiedProperty = property
        precondition(property.wrappedValue && copiedProperty.wrappedValue)
        precondition(bodyType(EnabledView.self) == Color.self)
        precondition(EnabledView().enabled)
        _ = EnabledView().body
        print("SDK isEnabled default, writable keypath, value-copy isolation and environment Body metadata: PASS; native propagation pending")
    }
}
