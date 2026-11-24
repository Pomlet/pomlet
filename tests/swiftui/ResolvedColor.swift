@testable import SwiftUI
import AppKit
private struct ThemeColor: Hashable, ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        Color.Resolved(linearRed: 0.25, linearGreen: 0.5, linearBlue: 0.75, opacity: 0.8)
    }
}
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Color.Resolved>.size == 4 * MemoryLayout<Float>.size)
        let color = Color(ThemeColor()).opacity(0.5)
        precondition(color.storage.red == 0.25 && abs(color.storage.opacity - 0.4) < 0.00001)
        let host = NSHostingController(rootView: Text(verbatim: "Theme color").foregroundColor(color))
        let field = host.view.subviews[0] as! NSTextField
        let rendered = field.textColor!.usingColorSpace(.sRGB)!
        precondition(abs(Double(rendered.redComponent) - 0.5370987304831942) < 0.00001)
        precondition(abs(Double(rendered.alphaComponent) - 0.4) < 0.00001)
        let resolved = Color(.sRGB, red: 0.5, green: 0, blue: 1, opacity: 1).resolve(in: EnvironmentValues())
        precondition(abs(resolved.linearRed - 0.21404114) < 0.00001 && resolved.linearBlue == 1)
        print("Resolved color layout, generic style construction, opacity and linear RGB rendering: PASS")
    }
}
