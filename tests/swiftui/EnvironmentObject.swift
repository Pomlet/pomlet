import SwiftUI
import AppKit
import Combine

// environmentObject(_:) on an ancestor supplies @EnvironmentObject properties of descendants, keyed by the
// object's type; its projected value binds the object's properties.
private final class Settings: ObservableObject {
    @Published var title = "start"
}

private final class Other: ObservableObject {
    @Published var count = 7
}

private struct Reader: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var other: Other

    var body: some View {
        Text(verbatim: "\(settings.title) \(other.count)")
    }
}

private struct Writer: View {
    @EnvironmentObject private var settings: Settings

    var body: some View {
        let title = $settings.title
        title.wrappedValue = "bound"
        return Text(verbatim: settings.title)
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
        let settings = Settings()

        precondition(shown(Reader().environmentObject(settings).environmentObject(Other())) == ["start 7"])
        precondition(shown(VStack { Reader() }.environmentObject(Other()).environmentObject(settings)) == ["start 7"])
        precondition(shown(Writer().environmentObject(settings)) == ["bound"])
        precondition(settings.title == "bound")
        print("EnvironmentObject from an ancestor's environmentObject: PASS")
    }
}
