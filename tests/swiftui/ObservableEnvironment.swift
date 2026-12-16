import SwiftUI
import AppKit
import Observation

// environment(_:) with an Observable object supplies @Environment(Type.self) below it, keyed by type; the
// optional form reads nil without one, and Bindable(_:) binds the object's properties.
private final class Model: Observable {
    var title = "start"
}

private final class Other: Observable {
    var count = 7
}

private struct Reader: View {
    @Environment(Model.self) private var model
    @Environment(Other.self) private var other

    var body: some View { Text(verbatim: "\(model.title) \(other.count)") }
}

private struct OptionalReader: View {
    @Environment(Model.self) private var model: Model?

    var body: some View { Text(verbatim: model?.title ?? "none") }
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
        let model = Model()

        precondition(shown(Reader().environment(model).environment(Other())) == ["start 7"])
        precondition(shown(VStack { Reader() }.environment(Other()).environment(model)) == ["start 7"])
        precondition(shown(OptionalReader()) == ["none"])
        precondition(shown(OptionalReader().environment(model)) == ["start"])

        let title = Bindable(model).title
        title.wrappedValue = "bound"
        precondition(model.title == "bound")
        print("Observable objects in the environment: PASS")
    }
}
