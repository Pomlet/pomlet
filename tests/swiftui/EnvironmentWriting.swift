import SwiftUI
import AppKit
import Darwin

@MainActor private func field(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField { return field }
    for child in view.subviews { if let found = field(child) { return found } }
    return nil
}

// The brightest opaque pixel the view draws.
@MainActor private func brightest<V: View>(_ root: V) -> Int {
    let host = NSHostingController(rootView: root)
    host.view.setFrameSize(CGSize(width: 200, height: 40))
    host.view.layoutSubtreeIfNeeded()
    var data = [UInt8](repeating: 0, count: 200 * 40 * 4)
    data.withUnsafeMutableBytes { bytes in
        let context = CGContext(data: bytes.baseAddress, width: 200, height: 40, bitsPerComponent: 8, bytesPerRow: 800, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        host.view.displayIgnoringOpacity(host.view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
    }
    var best = -1
    for pixel in stride(from: 0, to: data.count, by: 4) where data[pixel + 3] > 200 {
        best = max(best, Int(data[pixel]), Int(data[pixel + 1]), Int(data[pixel + 2]))
    }
    return best
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let dark = brightest(Text("Start").foregroundStyle(HierarchicalShapeStyle.primary).environment(\.colorScheme, .dark))
        let light = brightest(Text("Start").environment(\.colorScheme, .light))
        fputs("dark=\(dark) light=\(light)\n", stderr)
        precondition(dark > 200 && light >= 0 && light < 80)

        let host = NSHostingController(rootView: Text("Start").environment(\.font, .system(size: 30)))
        host.view.setFrameSize(CGSize(width: 200, height: 40))
        host.view.layoutSubtreeIfNeeded()
        precondition(field(host.view)!.font!.pointSize == 30)

        var scheme = EnvironmentValues()
        scheme.colorScheme = .dark
        precondition(scheme.colorScheme == .dark)
        print("ENVIRONMENT WRITING PASS")
    }
}
