import SwiftUI
import AppKit

private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    var proposals: [CGSize] = []
    var contentValue = 0
    weak var child: NSView?
}
@MainActor private final class Marker: NSView {
    var contentValue = 0
    override func draw(_ dirtyRect: NSRect) {
        (contentValue == 0 ? NSColor.red : NSColor.blue).setFill()
        NSBezierPath(rect: bounds).fill()
    }
}
private struct Child: NSViewControllerRepresentable {
    let counts: Counts
    let size: CGSize
    func makeCoordinator() -> Counts { counts }
    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = Marker(frame: CGRect(origin: .zero, size: size))
        counts.child = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {
        counts.updated += 1
        let marker = controller.view as! Marker
        if marker.contentValue != counts.contentValue {
            marker.contentValue = counts.contentValue
            marker.needsDisplay = true
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        counts.proposals.append(CGSize(width: proposal.width ?? -1, height: proposal.height ?? -1))
        return size
    }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Counts) { coordinator.dismantled += 1 }
}
@MainActor private func flush(_ host: NSViewController) {
    host.view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
}
@MainActor private func frame(_ child: NSView, in root: NSView) -> CGRect {
    var result = child.convert(child.bounds, to: root)
    if !root.isFlipped { result.origin.y = root.bounds.maxY - result.maxY }
    return result
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counts = Counts()
        autoreleasepool {
            func content(_ width: CGFloat?, _ height: CGFloat?, _ alignment: Alignment, _ size: CGSize = CGSize(width: 120, height: 80)) -> some View {
                Child(counts: counts, size: size).frame(width: width, height: height, alignment: alignment)
            }
            var host = Optional(NSHostingController(rootView: content(60, 40, .topLeading)))
            let root = host!.view
            root.frame = CGRect(x: 0, y: 0, width: 640, height: 480)
            flush(host!)
            let child = counts.child!
            precondition(frame(child, in: root) == CGRect(x: 290, y: 220, width: 120, height: 80), "topLeading overflow \(frame(child, in: root))")
            precondition(counts.proposals.contains(CGSize(width: 60, height: 40)))

            for _ in 0..<8 {
                child.needsDisplay = false
                let previousUpdates = counts.updated
                host!.rootView = content(60, 40, .topLeading)
                precondition(counts.updated > previousUpdates, "identical layout must still update child content")
                precondition(!child.needsDisplay, "identical frame and bounds must not dirty child")
            }
            let stableFrame = child.frame, stableBounds = child.bounds
            child.needsDisplay = false
            counts.contentValue = 1
            host!.rootView = content(60, 40, .topLeading)
            precondition(child.frame == stableFrame && child.bounds == stableBounds, "changed content keeps geometry")
            precondition((child as! Marker).contentValue == 1 && child.needsDisplay, "real child damage survives equal geometry")

            child.bounds.origin = CGPoint(x: 7, y: 9)
            child.needsDisplay = false
            host!.rootView = content(60, 40, .topLeading)
            precondition(child.bounds == stableBounds && child.needsDisplay, "restoring changed bounds must dirty child")
            child.frame.origin.x += 11
            child.needsDisplay = false
            host!.rootView = content(60, 40, .topLeading)
            precondition(child.frame == stableFrame && child.needsDisplay, "restoring changed frame must dirty child")

            child.needsDisplay = false
            host!.rootView = content(60, 40, .bottomTrailing)
            precondition(child.needsDisplay, "changed alignment must dirty placed child")
            flush(host!)
            precondition(frame(child, in: root) == CGRect(x: 230, y: 180, width: 120, height: 80), "bottomTrailing overflow")
            host!.rootView = content(nil, 40, .center, CGSize(width: 90, height: 50))
            flush(host!)
            precondition(frame(child, in: root) == CGRect(x: 275, y: 215, width: 90, height: 50), "nil axis uses latest child content")
            for width: CGFloat in [-20, 0, .infinity, .nan] {
                host!.rootView = content(width, 40, .topLeading)
                flush(host!)
                let expectedX: CGFloat = width.isFinite ? 320 : 260
                precondition(frame(child, in: root) == CGRect(x: expectedX, y: 220, width: 120, height: 80), "invalid dimension")
            }
            host!.rootView = content(60, 40, .topLeading)
            child.needsDisplay = false
            root.setFrameSize(CGSize(width: 300, height: 200))
            precondition(child.needsDisplay, "parent resize must dirty changed child geometry")
            flush(host!)
            precondition(frame(child, in: root) == CGRect(x: 120, y: 80, width: 120, height: 80), "parent resize")
            precondition(counts.child === child && counts.made == 1 && counts.dismantled == 0, "retained child identity")
            precondition(child.hitTest(CGPoint(x: child.frame.midX, y: child.frame.midY)) === child, "child hit area")
            var bytes = [UInt8](repeating: 0, count: 300 * 200 * 4)
            bytes.withUnsafeMutableBytes { storage in
                let context = CGContext(data: storage.baseAddress, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 1200, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                root.displayIgnoringOpacity(root.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
            }
            let painted = stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 0 }.count
            precondition(painted == 120 * 80, "unclipped child pixels \(painted)")
            host = nil
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
        precondition(counts.dismantled == 1, "one teardown")
        fputs("FRAME LAYOUT DAMAGE GEOMETRY PROPOSALS PIXELS HITTEST IDENTITY ARC PASS\n", stderr)
    }
}
