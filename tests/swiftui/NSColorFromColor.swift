import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0

        let rgb = NSColor(Color(.sRGB, red: 0.25, green: 0.5, blue: 0.75, opacity: 0.5))
        rgb.usingColorSpace(.sRGB)!.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        precondition(abs(red - 0.25) < 0.001 && abs(green - 0.5) < 0.001 && abs(blue - 0.75) < 0.001 && abs(alpha - 0.5) < 0.001)

        let native = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.8)
        NSColor(Color(nsColor: native)).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        precondition(abs(red - 0.2) < 0.001 && abs(blue - 0.6) < 0.001 && abs(alpha - 0.8) < 0.001)

        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor(Color.red).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 4, height: 4)).fill()
        image.unlockFocus()
        print("NSColor from Color: components, native colors and drawing: PASS")
    }
}
