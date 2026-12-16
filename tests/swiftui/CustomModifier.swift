import SwiftUI
import AppKit

// A custom ViewModifier's body runs with its content parameter standing for the modified view; applying the
// same modifier twice nests the bodies around the innermost content.
private struct Labeled: ViewModifier {
    let label: String

    func body(content: Content) -> some View {
        VStack { TupleView((Text(verbatim: label), content)) }
    }
}

private struct Hidden: ViewModifier {
    func body(content: Content) -> some View {
        Text(verbatim: "replaced")
    }
}

@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private func fields<V: View>(_ root: V) -> [NSTextField] {
    let host = NSHostingController(rootView: root)
    host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 200)
    host.view.layoutSubtreeIfNeeded()
    return views(NSTextField.self, in: host.view)
}

@MainActor private func shown<V: View>(_ root: V) -> [String] { fields(root).map(\.stringValue) }

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(shown(Text("body").modifier(Labeled(label: "title"))) == ["title", "body"])
        precondition(shown(Text("body").modifier(Labeled(label: "inner")).modifier(Labeled(label: "outer"))) == ["outer", "inner", "body"])
        precondition(shown(Text("body").modifier(Hidden())) == ["replaced"])

        let bold = fields(Text("weight").fontWeight(.bold))[0].font!
        let regular = fields(Text("weight").fontWeight(nil))[0].font!
        precondition(NSFontManager.shared.traits(of: bold).contains(.boldFontMask))
        precondition(!NSFontManager.shared.traits(of: regular).contains(.boldFontMask))
        print("custom ViewModifier bodies and View.fontWeight: PASS")
    }
}
