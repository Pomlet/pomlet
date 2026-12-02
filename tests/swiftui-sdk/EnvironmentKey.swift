// Custom environment keys, as Word's CocoaUI declares them, read their default
// value, keep written values per key, and reach content through .environment(_:_:).
import AppKit
import SwiftUI

private struct GeometryKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

private struct NameKey: EnvironmentKey {
    static let defaultValue = "default"
}

private extension EnvironmentValues {
    var geometry: CGRect? {
        get { self[GeometryKey.self] }
        set { self[GeometryKey.self] = newValue }
    }
}

private struct Probe: View {
    @Environment(\.geometry) var geometry
    let seen: (CGRect?) -> Void
    var body: some View {
        seen(geometry)
        return Color.clear
    }
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        var values = EnvironmentValues()
        precondition(values.geometry == nil && values[NameKey.self] == "default")

        let rect = CGRect(x: 1, y: 2, width: 3, height: 4)
        values.geometry = rect
        values[NameKey.self] += "!"
        var copy = values
        copy.geometry = nil
        precondition(values.geometry == rect && values[NameKey.self] == "default!" && copy.geometry == nil)
        precondition(values.lineLimit == nil)
        values.lineLimit = 2
        precondition(values.lineLimit == 2)

        var seen: CGRect?? = .none
        let host = NSHostingController(rootView: Probe { seen = $0 }.environment(\.geometry, rect))
        host.view.setFrameSize(CGSize(width: 20, height: 20))
        host.view.layoutSubtreeIfNeeded()
        precondition(seen == .some(rect))
        print("Apple SDK custom environment keys, defaults, writes and .environment(_:_:): PASS")
    }
}
