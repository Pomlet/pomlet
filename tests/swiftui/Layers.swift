@testable import SwiftUI
import AppKit

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let color = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        let background = NSHostingController(rootView: Text(verbatim: "Foreground").background(color))
        let backgroundLayers = background.view.subviews[0]
        precondition(backgroundLayers.subviews.count == 2)
        let foreground = backgroundLayers.subviews[1] as! NSTextField
        precondition(foreground.stringValue == "Foreground")
        background.rootView = Text(verbatim: "Updated foreground").background(color)
        precondition(backgroundLayers.subviews[1] === foreground && foreground.stringValue == "Updated foreground")
        var overlay: NSHostingController<ModifiedContent<Color, _OverlayModifier<Text>>>? = NSHostingController(rootView: ModifiedContent(content: color, modifier: _OverlayModifier(overlay: Text(verbatim: "Overlay"))))
        let root = overlay!.view
        let layers = root.subviews[0]
        precondition(layers.subviews.count == 2)
        let label = layers.subviews[1] as! NSTextField
        precondition(label.frame.midX == layers.bounds.midX && label.frame.midY == layers.bounds.midY)
        root.setFrameSize(NSSize(width: 480, height: 120))
        precondition(label.frame.midX == layers.bounds.midX && label.frame.midY == layers.bounds.midY)
        overlay!.rootView = ModifiedContent(content: color, modifier: _OverlayModifier(overlay: Text(verbatim: "Updated overlay"), alignment: .topLeading))
        precondition(layers.subviews[1] === label && label.stringValue == "Updated overlay")
        precondition(label.frame.minX == layers.bounds.minX && label.frame.maxY == layers.bounds.maxY)
        if ProcessInfo.processInfo.environment["POMLET_LAYERS_WINDOW"] == "1" {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet layers rendering probe"
            window.contentView = root
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
            window.contentView = nil
        }
        overlay = nil
        precondition(layers.subviews.isEmpty)
        print("Background and overlay ordering, alignment, resizing, updates and removal: PASS")
    }
}
