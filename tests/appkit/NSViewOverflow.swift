import AppKit

private final class Marker: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.red.setFill()
        NSBezierPath(rect: bounds).fill()
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(!NSView().clipsToBounds, "native default does not clip")

        for clipped in [false, true] {
            let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
            let container = NSView(frame: CGRect(x: 100, y: 80, width: 60, height: 40))
            container.clipsToBounds = clipped
            let child = Marker(frame: CGRect(x: 0, y: -40, width: 120, height: 80))
            root.addSubview(container)
            container.addSubview(child)

            var bytes = [UInt8](repeating: 0, count: 300 * 200 * 4)
            bytes.withUnsafeMutableBytes { storage in
                let context = CGContext(data: storage.baseAddress, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 1200, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                root.displayIgnoringOpacity(root.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
            }
            let painted = stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 0 }.count
            precondition(painted == (clipped ? 60 * 40 : 120 * 80), "clipsToBounds=\(clipped), painted=\(painted)")
            precondition(root.hitTest(CGPoint(x: 120, y: 100)) === child, "inside event reaches child")
            precondition(root.hitTest(CGPoint(x: 200, y: 100)) !== child, "overflow painting does not expand event bounds")
        }

        fputs("NSVIEW OVERFLOW CLIPS PROPERTY PIXELS HIT AREAS PASS\n", stderr)
    }
}
