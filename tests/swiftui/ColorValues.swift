@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(Color(.sRGB, white: 0.5) == Color(.sRGB, red: 0.5, green: 0.5, blue: 0.5, opacity: 1))
        precondition(Color(hue: 0, saturation: 1, brightness: 1) == Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1))
        precondition(Color(hue: 1.0 / 3, saturation: 1, brightness: 1) == Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1))
        precondition(Color(.sRGB, white: 0.5, opacity: 0.8).opacity(0.5).storage.opacity == 0.4)
        precondition(Set([Color(.sRGB, white: 0.5), Color(.sRGB, white: 0.5)]).count == 1)
        let native = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.8)
        let wrapped = Color(nsColor: native)
        precondition(abs(wrapped.storage.red - 0.2) < 0.00001 && abs(wrapped.storage.opacity - 0.8) < 0.00001)
        let fromCG = Color(native.cgColor)
        precondition(abs(fromCG.storage.green - 0.4) < 0.00001)
        for color in [Color.red, .blue, .gray, .black, .white, .clear, .orange, .primary, .secondary] {
            let host = NSHostingController(rootView: Text(verbatim: "Color").foregroundColor(color))
            let field = host.view.subviews[0] as! NSTextField
            precondition(field.textColor != nil)
        }
        let host = NSHostingController(rootView: Text(verbatim: "Native color").foregroundColor(wrapped))
        let field = host.view.subviews[0] as! NSTextField
        precondition(field.textColor === native)
        host.rootView = Text(verbatim: "Default color").foregroundColor(nil)
        precondition(field.textColor != nil)
        print("Color constructors, standard names, hashing, opacity and native text colors: PASS")
    }
}
