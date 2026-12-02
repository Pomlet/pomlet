import AppKit

private final class Backdrop: NSView {
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) { NSColor.black.setFill(); NSBezierPath(rect: bounds).fill() }
}
private final class Marker: NSView {
    override func draw(_ dirtyRect: NSRect) { NSColor.red.setFill(); NSBezierPath(rect: bounds).fill() }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let root = Backdrop(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let container = NSView(frame: CGRect(x: 100, y: 80, width: 60, height: 40))
        let child = Marker(frame: CGRect(x: 0, y: -40, width: 120, height: 80))
        root.addSubview(container)
        let inner = NSView(frame: CGRect(x: 0, y: 0, width: 60, height: 40))
        container.addSubview(inner)
        inner.addSubview(child)
        let window = NSWindow(contentRect: CGRect(x: 32, y: 32, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.title = "Pomlet Frame Overflow Test"
        window.contentView = root
        if CommandLine.arguments.contains("--oracle") {
            for clipped in [false, true] {
                container.clipsToBounds = clipped
                var bytes = [UInt8](repeating: 0, count: 300 * 200 * 4)
                bytes.withUnsafeMutableBytes { storage in
                    let context = CGContext(data: storage.baseAddress, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 1200, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                    root.displayIgnoringOpacity(root.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
                }
                let red = stride(from: 0, to: bytes.count, by: 4).filter { bytes[$0] == 255 && bytes[$0 + 1] == 0 && bytes[$0 + 2] == 0 }.count
                precondition(red == (clipped ? 2400 : 9600), "attached window native pixel oracle")
            }
            fputs("ATTACHED WINDOW PIXEL ORACLE PASS\n", stderr)
            return
        }

        window.orderFront(nil)
        var previous = ""
        let deadline = Date(timeIntervalSinceNow: 60)
        while Date() < deadline {
            let phase = (try? String(contentsOfFile: "/private/var/pomlet-tests/window-clips/phase.txt", encoding: .utf8)) ?? ""
            if phase != previous {
                if phase == "done" { break }
                if phase == "clip" { container.clipsToBounds = true }
                if phase == "move" { container.setFrameOrigin(CGPoint(x: 110, y: 90)) }
                if phase == "open-again" { container.clipsToBounds = false }
                if phase == "resize" { window.setContentSize(CGSize(width: 400, height: 250)) }
                root.needsDisplay = true
                window.display()
                window.flush()
                fputs("WINDOW_PHASE \(phase)\n", stderr)
                fflush(stderr)
                previous = phase
            }
            usleep(20_000)
        }
        window.orderOut(nil)
        fputs("WINDOW PIXEL FIXTURE EXIT\n", stderr)
    }
}
