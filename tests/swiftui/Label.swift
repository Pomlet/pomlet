import SwiftUI
import AppKit

// Label shows its title and icon through the label style in its environment: titleAndIcon (the macOS
// default) shows both, titleOnly the title, iconOnly the icon; a custom style gets both parts.
private struct Bracketed: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack { TupleView((Text(verbatim: "["), configuration.title, Text(verbatim: "]"))) }
    }
}

@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func shown<V: View>(_ root: V) -> (texts: [String], images: Int) {
    let host = NSHostingController(rootView: root)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 100)
    host.view.layoutSubtreeIfNeeded()
    return (views(NSTextField.self, in: host.view).map(\.stringValue), views(NSImageView.self, in: host.view).count)
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let label = Label("Title", systemImage: "star")

        let both = shown(label)
        precondition(both.texts == ["Title"], "\(both)")
        precondition(shown(label.labelStyle(.titleAndIcon)) == both)
        precondition(shown(label.labelStyle(.titleOnly)).texts == ["Title"])
        precondition(shown(label.labelStyle(.titleOnly)).images == 0)
        precondition(shown(label.labelStyle(.iconOnly)).texts == [])
        precondition(shown(label.labelStyle(.iconOnly)).images == both.images)
        precondition(shown(label.labelStyle(Bracketed())).texts == ["[", "Title", "]"])
        precondition(shown(VStack { label }.labelStyle(.titleOnly)).texts == ["Title"])
        precondition(shown(Label(title: { Text(verbatim: "custom") }, icon: { Text(verbatim: "*") })).texts == ["*", "custom"])
        print("Label styles: PASS")
    }
}
