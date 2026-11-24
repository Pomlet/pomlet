@testable import SwiftUI
import AppKit

func findField(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField { return field }
    for child in view.subviews {
        if let field = findField(child) { return field }
    }
    return nil
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let original = Text(verbatim: "WiA").font(.system(size: 20)).foregroundColor(.red)
        let host = NSHostingController(rootView: original.tracking(4))
        host.view.layoutSubtreeIfNeeded()
        let field = findField(host.view)!
        precondition(field.stringValue == "WiA")
        precondition((field.attributedStringValue.attribute(.kern, at: 0, effectiveRange: nil) as! NSNumber).doubleValue == 4)
        let font = field.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
        precondition(font.pointSize == 20)
        precondition((field.attributedStringValue.attribute(.foregroundColor, at: 0, effectiveRange: nil) as! NSColor).isEqual(NSColor.red))
        let width = field.attributedStringValue.size().width
        let plain = NSAttributedString(string: "WiA", attributes: [.font: font]).size().width
        precondition(abs(Double(width-plain)-12) < 0.1)
        host.rootView = original.tracking(-2)
        host.view.layoutSubtreeIfNeeded()
        precondition(findField(host.view) === field)
        precondition((field.attributedStringValue.attribute(.kern, at: 0, effectiveRange: nil) as! NSNumber).doubleValue == -2)
        precondition(abs(Double(field.attributedStringValue.size().width-plain)+6) < 0.1)
        host.rootView = original.tracking(4).tracking(0)
        host.view.layoutSubtreeIfNeeded()
        precondition(field.attributedStringValue.attribute(.kern, at: 0, effectiveRange: nil) == nil)
        host.rootView = original
        host.view.layoutSubtreeIfNeeded()
        precondition(field.attributedStringValue.attribute(.kern, at: 0, effectiveRange: nil) == nil)
        precondition(field.font!.pointSize == 20)
        precondition(field.textColor!.isEqual(NSColor.red))
        fputs("TRACKING BRIDGE PASS\n", stderr)
    }
}
