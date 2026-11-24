@testable import SwiftUI
import AppKit

@MainActor func separatorAlpha(_ view: NSView) -> UInt8 {
    var pixels = [UInt8](repeating: 0, count: 100 * 4)
    return pixels.withUnsafeMutableBytes { bytes in
        let bitmap = CGContext(data: bytes.baseAddress, width: 100, height: 1, bitsPerComponent: 8, bytesPerRow: 100 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bitmap.clear(CGRect(x: 0, y: 0, width: 100, height: 1))
        let context = NSGraphicsContext(cgContext: bitmap, flipped: false)
        view.displayIgnoringOpacity(view.bounds, in: context)
        bitmap.flush()
        return bytes[50 * 4 + 3]
    }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Divider>.size == 0)
        precondition(MemoryLayout<Divider>.stride == 1)
        precondition(MemoryLayout<Divider>.alignment == 1)
        precondition(Divider.Body.self == Never.self)
        let divider = Divider()
        let copies = [divider, divider]
        let host = NSHostingController(rootView: copies[1])
        host.view.frame = NSRect(x: 0, y: 0, width: 100, height: 1)
        host.view.layoutSubtreeIfNeeded()
        let separator = host.view.subviews[0]
        separator.frame = host.view.bounds
        precondition(separatorAlpha(separator) > 0, "separator paints a visible pixel")
        fputs("DIVIDER PASS\n", stderr)
    }
}
