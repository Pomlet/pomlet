import SwiftUI
import AppKit
import Darwin

@MainActor private func field(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField { return field }
    for child in view.subviews { if let found = field(child) { return found } }
    return nil
}

@MainActor private func render(_ view: NSView) {
    var data = [UInt8](repeating: 0, count: 120 * 30 * 4)
    data.withUnsafeMutableBytes { bytes in
        let context = CGContext(data: bytes.baseAddress, width: 120, height: 30, bitsPerComponent: 8, bytesPerRow: 480, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let label: Text = Text("Start").foregroundStyle(Color.white)
        let host = NSHostingController(rootView: HStack { label }.foregroundStyle(Color.black))
        host.view.setFrameSize(CGSize(width: 120, height: 30))
        render(host.view)
        let white = field(host.view)!.textColor!.cgColor
        precondition((white.components ?? []).dropLast().allSatisfy { $0 > 0.99 })

        let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        let inherited = NSHostingController(rootView: HStack { Text("Start").foregroundStyle(HierarchicalShapeStyle.primary) }.foregroundStyle(red))
        inherited.view.setFrameSize(CGSize(width: 120, height: 30))
        render(inherited.view)
        let primary = field(inherited.view)!.textColor!.usingColorSpace(.sRGB)!
        precondition(primary.redComponent > 0.99 && primary.blueComponent < 0.01)
        print("TEXT FOREGROUND STYLE PASS")
    }
}
