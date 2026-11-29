import SwiftUI
import AppKit
import Darwin

@MainActor private func field(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField { return field }
    for child in view.subviews { if let found = field(child) { return found } }
    return nil
}

@MainActor private func render(_ view: NSView) {
    var data = [UInt8](repeating: 0, count: 200 * 40 * 4)
    data.withUnsafeMutableBytes { bytes in
        let context = CGContext(data: bytes.baseAddress, width: 200, height: 40, bitsPerComponent: 8, bytesPerRow: 800, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
    }
}

@MainActor private func color<V: View>(_ name: String, _ root: V) -> NSColor {
    let host = NSHostingController(rootView: root)
    host.view.setFrameSize(CGSize(width: 200, height: 40))
    host.view.layoutSubtreeIfNeeded()
    render(host.view)
    guard let found = field(host.view) else {
        fputs("\(name): no text field\n", stderr)
        exit(1)
    }
    let rgb = found.textColor!.usingColorSpace(.sRGB)!
    fputs("\(name): \(rgb.redComponent) \(rgb.greenComponent) \(rgb.blueComponent)\n", stderr)
    return rgb
}

private func isWhite(_ color: NSColor) -> Bool {
    color.redComponent > 0.99 && color.greenComponent > 0.99 && color.blueComponent > 0.99
}

private struct ProminentStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Color.white).padding(4).background(Color.blue)
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var failed = false
        if !isWhite(color("style", Button("Start") {}.buttonStyle(ProminentStyle()))) { failed = true }
        if !isWhite(color("inherited", Button("Start") {}.foregroundStyle(Color.white))) { failed = true }
        if !isWhite(color("label", Button {} label: { Text("Start").foregroundColor(.white) })) { failed = true }
        precondition(!failed)
        print("BUTTON LABEL COLOR PASS")
    }
}
