import SwiftUI
import AppKit
import Foundation

@main private struct NativeTextIdleProbe {
    @MainActor private static func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField { return field }
        for child in view.subviews {
            if let field = textField(in: child) { return field }
        }
        return nil
    }

    @MainActor static func main() {
        func text(_ value: String, size: CGFloat = 16, color: Color = .red, tracking: CGFloat = 0) -> Text {
            Text(verbatim: value).font(.system(size: size)).foregroundColor(color).tracking(tracking)
        }

        let host = NSHostingController(rootView: text("steady"))
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 80)
        guard let field = textField(in: host.view) else { fatalError("Hosted native text field missing") }

        func update(_ value: Text, redraw: Bool, label: String) {
            field.needsDisplay = false
            host.rootView = value
            precondition(textField(in: host.view) === field, "\(label): field identity must survive")
            precondition(field.needsDisplay == redraw, "\(label): expected field redraw=\(redraw)")
        }

        for _ in 0..<8 { update(text("steady"), redraw: false, label: "identical plain text") }
        update(text("changed"), redraw: true, label: "changed string")
        precondition(field.stringValue == "changed")
        update(text("changed", size: 22), redraw: true, label: "changed font")
        precondition(field.font?.pointSize == 22)
        update(text("changed", size: 22, color: .blue), redraw: true, label: "changed color")
        precondition(field.textColor?.isEqual(NSColor.blue) == true)
        update(text("changed", size: 22, color: .blue, tracking: 2), redraw: true, label: "enable tracking")
        precondition((field.attributedStringValue.attribute(.kern, at: 0, effectiveRange: nil) as? NSNumber)?.doubleValue == 2)
        for _ in 0..<8 { update(text("changed", size: 22, color: .blue, tracking: 2), redraw: false, label: "identical tracked text") }
        update(text("changed", size: 22, color: .blue, tracking: 3), redraw: true, label: "changed tracking")
        update(text("changed", size: 22, color: .blue), redraw: true, label: "remove tracking")
        precondition(field.attributedStringValue.attribute(.kern, at: 0, effectiveRange: nil) == nil)
        update(text("changed", size: 22, color: .blue), redraw: false, label: "plain after tracking")
        update(text("changed", size: 22, color: .blue, tracking: .infinity), redraw: false, label: "nonfinite tracking remains plain")

        field.stringValue = "external mutation"
        update(text("changed", size: 22, color: .blue), redraw: true, label: "restore native string mutation")
        precondition(field.stringValue == "changed")
        field.font = NSFont.systemFont(ofSize: 11)
        update(text("changed", size: 22, color: .blue), redraw: true, label: "restore native font mutation")
        field.textColor = .red
        update(text("changed", size: 22, color: .blue), redraw: true, label: "restore native color mutation")
        update(text("", size: 22, color: .blue), redraw: true, label: "empty string")
        update(text("", size: 22, color: .blue), redraw: false, label: "identical empty string")
        print("NativeTextIdle identical and changed native values PASS")
    }
}
