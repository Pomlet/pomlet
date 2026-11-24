import AppKit
import SwiftUI

@MainActor private final class PixelRoot: NSView {
    var damage: [NSRect] = []
    var destination: CGContext!

    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        NSBezierPath(rect: dirtyRect).fill()
    }

    override func displayIgnoringOpacity(_ rect: NSRect) {
        damage.append(rect)
        super.displayIgnoringOpacity(rect,
            in: NSGraphicsContext(cgContext: destination, flipped: false))
    }
}

@MainActor private func descendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap { descendants($0) }
}

private func bitmap() -> CGContext {
    CGContext(data: nil, width: 200, height: 120, bitsPerComponent: 8,
        bytesPerRow: 200 * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

private func pixels(_ context: CGContext) -> [UInt8] {
    Array(UnsafeRawBufferPointer(start: context.data!, count: 200 * 120 * 4))
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for scale: CGFloat in [1, 0.8] {
            for kind in 0..<3 {
                let bar = kind == 1
                let tiny = kind == 2
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                    styleMask: .borderless, backing: .buffered, defer: false)
                let root = PixelRoot(frame: NSRect(x: 0, y: 0, width: 200, height: 120))
                root.clipsToBounds = true
                window.contentView = root
                let progress = bar
                    ? AnyView(ProgressView(value: Double?.none))
                    : AnyView(ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .red)))
                let host = NSHostingController(rootView: progress)
                host.view.frame = root.bounds
                root.addSubview(host.view)
                let indicators = descendants(host.view).filter {
                    String(describing: type(of: $0)).contains("NativeProgressIndicator")
                }
                precondition(indicators.count == 1)
                let indicator = indicators[0]
                // Isolate repaint behavior from intermediate hosted controller geometry.
                indicator.removeFromSuperview()
                host.view.removeFromSuperview()
                root.addSubview(indicator)
                let size = NSSize(width: tiny ? 0.5 : (bar ? 80 : 24),
                    height: tiny ? 0.5 : (bar ? 6 : 24))
                indicator.frame = NSRect(x: 60.25, y: 40.25,
                    width: size.width * scale, height: size.height * scale)
                indicator.bounds = NSRect(origin: .zero, size: size)
                indicator.clipsToBounds = false

                let persistent = bitmap()
                let reference = bitmap()
                root.destination = persistent
                root.displayIgnoringOpacity(root.bounds)
                var previous = pixels(persistent)
                for tick in 0..<6 {
                    for view in descendants(root) { view.needsDisplay = false }
                    root.damage.removeAll()
                    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
                    precondition(indicator.needsDisplay, "real timer dirties the indicator")
                    indicator.displayIfNeeded()
                    precondition(!root.damage.isEmpty, "dirty paint reaches the opaque ancestor")
                    let incremental = pixels(persistent)
                    if !tiny {
                        precondition(incremental != previous, "timer advances painted progress pixels")
                    }

                    root.destination = reference
                    reference.clear(root.bounds)
                    root.displayIgnoringOpacity(root.bounds)
                    let full = pixels(reference)
                    root.destination = persistent
                    let different = zip(incremental, full).filter { $0 != $1 }.count
                    print("PROGRESS REPAINT scale=\(scale) bar=\(bar) tiny=\(tiny) tick=\(tick) differentBytes=\(different)")
                    precondition(different == 0, "dirty repaint must erase the old phase and match a full redraw")
                    previous = incremental
                }
                window.contentView = nil
            }
        }
        print("PASS progress persistent dirty repaint equals full redraw")
    }
}
