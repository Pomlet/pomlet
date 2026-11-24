import AppKit
import SwiftUI
import Darwin

@MainActor private final class DamageRoot: NSView {
    var damage: [NSRect] = []
    override var isOpaque: Bool { true }
    override func displayIgnoringOpacity(_ rect: NSRect) { damage.append(rect) }
}

@MainActor private func descendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap { descendants($0) }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for scale: CGFloat in [1, 0.8] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                styleMask: .borderless, backing: .buffered, defer: false)
            let root = DamageRoot(frame: NSRect(x: 0, y: 0, width: 200, height: 120))
            root.clipsToBounds = true
            window.contentView = root
            let host = NSHostingController(rootView: ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .red)))
            host.view.frame = root.bounds
            root.addSubview(host.view)
            let indicators = descendants(host.view).filter {
                String(describing: type(of: $0)).contains("NativeProgressIndicator")
            }
            precondition(indicators.count == 1, "owned runtime has exactly one progress indicator")
            let indicator = indicators[0]
            indicator.removeFromSuperview()
            root.addSubview(indicator)
            indicator.frame = NSRect(x: 60, y: 40, width: 24 * scale, height: 24 * scale)
            indicator.bounds = NSRect(x: 0, y: 0, width: 24, height: 24)
            indicator.clipsToBounds = false
            indicator.needsDisplay = false
            root.damage.removeAll()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
            precondition(indicator.needsDisplay, "real animation timer dirties the indicator")
            root.damage.removeAll()
            indicator.displayIfNeeded()
            precondition(!root.damage.isEmpty, "progress damage reaches the opaque root")
            let expected = root.convert(indicator.bounds, from: indicator)
            let actual = root.damage.reduce(NSRect.null) { $0.union($1) }
            print("PROGRESS DAMAGE scale=\(scale) expected=\(expected) actual=\(actual)")
            fflush(stdout)
            let epsilon: CGFloat = 1e-5
            precondition(actual.minX <= expected.minX + epsilon &&
                         actual.minY <= expected.minY + epsilon &&
                         actual.maxX >= expected.maxX - epsilon &&
                         actual.maxY >= expected.maxY - epsilon &&
                         actual.width <= expected.width + 2 &&
                         actual.height <= expected.height + 2,
                         "animation invalidates outward-rounded indicator paint bounds, not the whole viewport")
            window.contentView = nil
        }
        print("PASS progress real timer bounds damage at two scales from real timer ticks")
    }
}
