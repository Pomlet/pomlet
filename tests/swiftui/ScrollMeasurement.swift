@testable import SwiftUI
import AppKit

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let proposals: [(String, ProposedViewSize)] = [
            ("ideal", ProposedViewSize(width: nil, height: nil)), ("zero", ProposedViewSize(width: 0, height: 0)), ("infinite", ProposedViewSize(width: CGFloat.infinity, height: CGFloat.infinity)),
            ("finite", ProposedViewSize(width: 320, height: 240)),
            ("resized", ProposedViewSize(width: 525, height: 966)),
            ("widthNil", ProposedViewSize(width: nil, height: 240)),
            ("heightNil", ProposedViewSize(width: 320, height: nil))
        ]
        let shortCases: [(Axis.Set, CGSize)] = [(Axis.Set.vertical, CGSize(width: 20, height: 240)),
                                 (Axis.Set.horizontal, CGSize(width: 320, height: 30)),
                                 ([.horizontal, .vertical], CGSize(width: 320, height: 240))]
        for (axes, expected) in shortCases {
            let mount = HostedControllerMount(NativeScrollContent(content: Color.red.frame(width: 20, height: 30), axes: axes, showsIndicators: false))
            let result = mount.measure(ProposedViewSize(width: 320, height: 240))
            guard let result else { fputs("SCROLL MISSING SHORT MEASUREMENT\n", stderr); exit(21) }
            precondition(result == expected, "native short fixed child must not expand the non-scrolling axis")
            mount.dismantle()
        }
        for (label, axes) in [("vertical", Axis.Set.vertical), ("horizontal", .horizontal), ("both", [.horizontal, .vertical])] {
            let mount = HostedControllerMount(NativeScrollContent(content: Color.red.frame(width: 1000, height: 1200), axes: axes, showsIndicators: false))
            for (name, proposal) in proposals {
                guard let result = mount.measure(proposal) else {
                    fputs("SCROLL MISSING MEASUREMENT \(label) \(name)\n", stderr)
                    exit(21)
                }
                // These sizes are native SDK oracle results for the fixed1000x1200 child.
                let expected: CGSize
                switch (label, name) {
                case (_, "ideal"): expected = CGSize(width: 1000, height: 1200)
                case ("vertical", "zero"): expected = CGSize(width: 1000, height: 0)
                case ("horizontal", "zero"): expected = CGSize(width: 0, height: 1200)
                case ("both", "zero"): expected = .zero
                case ("vertical", "infinite"): expected = CGSize(width: 1000, height: CGFloat.infinity)
                case ("horizontal", "infinite"): expected = CGSize(width: CGFloat.infinity, height: 1200)
                case ("both", "infinite"): expected = CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
                case ("vertical", "finite"): expected = CGSize(width: 1000, height: 240)
                case ("horizontal", "finite"): expected = CGSize(width: 320, height: 1200)
                case ("both", "finite"): expected = CGSize(width: 320, height: 240)
                case ("vertical", "resized"): expected = CGSize(width: 1000, height: 966)
                case ("horizontal", "resized"): expected = CGSize(width: 525, height: 1200)
                case ("both", "resized"): expected = CGSize(width: 525, height: 966)
                case ("vertical", "widthNil"), ("both", "widthNil"): expected = CGSize(width: 1000, height: 240)
                case ("horizontal", "widthNil"): expected = CGSize(width: 1000, height: 1200)
                case ("horizontal", "heightNil"), ("both", "heightNil"): expected = CGSize(width: 320, height: 1200)
                case ("vertical", "heightNil"): expected = CGSize(width: 1000, height: 1200)
                default: fatalError("uncovered oracle case")
                }
                precondition(result == expected, "\(label) \(name): \(result) != \(expected)")
            }
            let scroll = mount.controller.view as! NSScrollView
            let document = scroll.documentView!
            scroll.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
            precondition(document.frame.size == CGSize(width: 1000, height: 1200), "fixed child overflow is preserved")
            document.scroll(CGPoint(x: axes.contains(.horizontal) ? 680 : 0, y: axes.contains(.vertical) ? 960 : 0))
            precondition(scroll.contentView.bounds.origin != .zero, "document content beyond viewport is reachable")
            scroll.frame = CGRect(x: 0, y: 0, width: 525, height: 966)
            precondition(scroll.documentView === document && document.frame.size == CGSize(width: 1000, height: 1200))
            mount.dismantle()
            precondition(scroll.documentView == nil)
        }
        fputs("SCROLL MEASUREMENT24 ORACLE CASES, FIXED OVERFLOW, REACHABILITY, RETAINED RESIZE AND CLEANUP PASS\n", stderr)
    }
}
