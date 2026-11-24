import AppKit

private final class Marker: NSView {
    var lastDirtyRect: CGRect?
    override func draw(_ dirtyRect: NSRect) {
        lastDirtyRect = dirtyRect
        NSColor.red.setFill()
        NSBezierPath(rect: CGRect(x: 0, y: -40, width: 120, height: 80)).fill()
    }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let container = NSView(frame: CGRect(x: 100, y: 80, width: 60, height: 40))
        let child = Marker(frame: CGRect(x: 0, y: 0, width: 60, height: 40))
        root.addSubview(container)
        container.addSubview(child)
        let window = NSWindow(contentRect: root.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = root
        for clipped in [false, true] {
            container.clipsToBounds = clipped
            child.lastDirtyRect = nil
            var bytes = [UInt8](repeating: 0, count: 300 * 200 * 4)
            bytes.withUnsafeMutableBytes { storage in
                let context = CGContext(data: storage.baseAddress, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 1200, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                root.displayIgnoringOpacity(root.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
            }
            let painted = stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 0 }.count
            precondition(painted == (clipped ? 2400 : 9600), "custom painting outside view bounds")
            let expected = clipped ? CGRect(x: 0, y: 0, width: 60, height: 40) : CGRect(x: -100, y: -80, width: 300, height: 200)
            precondition(child.lastDirtyRect == expected, "native dirty rectangle \(String(describing: child.lastDirtyRect))")
        }
        fputs("OWN DRAW RECT OUTSIDE BOUNDS CLIP PIXELS PASS\n", stderr)
    }
}
