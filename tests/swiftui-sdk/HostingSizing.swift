import AppKit
import SwiftUI
import Darwin

@MainActor
private func check(_ actual: CGSize, _ expected: CGSize, _ label: String) {
    guard actual == expected else {
        fputs("HOSTING SIZING FAIL \(label): \(actual), expected \(expected)\n", stderr)
        fflush(stderr)
        preconditionFailure(label)
    }
}

private final class IntrinsicView: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 73, height: 19) }
}

private struct IntrinsicLeaf: NSViewRepresentable {
    func makeNSView(context: Context) -> IntrinsicView { IntrinsicView(frame: .zero) }
    func updateNSView(_ view: IntrinsicView, context: Context) {}
}

private struct UnsupportedMaximumLeaf: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView(frame: NSRect(x: 0, y: 0, width: 77, height: 33)) }
    func updateNSView(_ view: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        if proposal.width?.isInfinite == true || proposal.height?.isInfinite == true { return nil }
        return CGSize(width: proposal.width == 0 ? 40 : 70, height: proposal.height == 0 ? 20 : 30)
    }
}

private struct UnsupportedFlexibleLeaf: NSViewRepresentable {
    let vertical: Bool
    func makeNSView(context: Context) -> NSView {
        NSView(frame: NSRect(x: 0, y: 0, width: vertical ? 20 : 30, height: vertical ? 30 : 20))
    }
    func updateNSView(_ view: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        if proposal.width?.isInfinite == true || proposal.height?.isInfinite == true { return nil }
        return vertical ? CGSize(width: 20, height: max(0, proposal.height ?? 30))
                        : CGSize(width: max(0, proposal.width ?? 30), height: 20)
    }
}

@main
private struct Main {
    @MainActor static func main() {
        fputs("HOSTING SIZING ENTER\n", stderr)
        fflush(stderr)
        _ = NSApplication.shared
        precondition(NSHostingSizingOptions.minSize.rawValue == 1)
        precondition(NSHostingSizingOptions.intrinsicContentSize.rawValue == 2)
        precondition(NSHostingSizingOptions.maxSize.rawValue == 4)
        precondition(NSHostingSizingOptions.preferredContentSize.rawValue == 16)
        precondition(NSHostingSizingOptions.standardBounds.rawValue == 7)

        let minimum = NSHostingController(rootView: Color.clear.frame(minWidth: 1064, minHeight: 810))
        precondition(minimum.sizingOptions == .standardBounds)
        check(minimum.view.frame.size, .zero, "initial frame")
        check(minimum.view.intrinsicContentSize, CGSize(width: 1064, height: 810), "minimum ideal")
        check(minimum.view.fittingSize, CGSize(width: 1064, height: 810), "minimum fitting")
        check(minimum.sizeThatFits(in: CGSize(width: 525, height: 943)), CGSize(width: 1064, height: 943), "minimum offered")
        check(minimum.sizeThatFits(in: .zero), CGSize(width: 1064, height: 810), "minimum zero")

        let flexible = NSHostingController(rootView: Color.clear.frame(minWidth: 40, idealWidth: 70, maxWidth: 100, minHeight: 20, idealHeight: 30, maxHeight: 50))
        check(flexible.view.intrinsicContentSize, CGSize(width: 70, height: 30), "flexible ideal")
        check(flexible.sizeThatFits(in: .zero), CGSize(width: 40, height: 20), "flexible minimum")
        check(flexible.sizeThatFits(in: CGSize(width: 200, height: 200)), CGSize(width: 100, height: 50), "flexible maximum")

        let fixed = NSHostingController(rootView: Color.clear.frame(width: 80, height: 30))
        check(fixed.view.fittingSize, CGSize(width: 80, height: 30), "fixed initial")
        fixed.rootView = Color.clear.frame(width: 140, height: 60)
        check(fixed.view.fittingSize, CGSize(width: 140, height: 60), "fixed update")
        check(fixed.sizeThatFits(in: CGSize(width: 17, height: 23)), CGSize(width: 140, height: 60), "fixed offered")

        for options: NSHostingSizingOptions in [[], .minSize, .maxSize] {
            fixed.sizingOptions = options
            check(fixed.view.fittingSize, .zero, "disabled fitting")
            check(fixed.view.intrinsicContentSize, CGSize(width: -1, height: -1), "disabled intrinsic")
            check(fixed.sizeThatFits(in: .zero), CGSize(width: 140, height: 60), "disabled explicit sizing")
        }
        fixed.sizingOptions = .preferredContentSize
        check(fixed.view.fittingSize, CGSize(width: 140, height: 60), "preferred fitting")
        check(fixed.view.intrinsicContentSize, CGSize(width: -1, height: -1), "preferred intrinsic")
        fixed.sizingOptions = .intrinsicContentSize
        check(fixed.view.intrinsicContentSize, CGSize(width: 140, height: 60), "reenabled intrinsic")

        let empty = NSHostingController(rootView: EmptyView())
        check(empty.view.fittingSize, CGSize(width: 10, height: 10), "empty ideal")
        check(empty.sizeThatFits(in: CGSize(width: 29, height: 37)), CGSize(width: 29, height: 37), "empty offered")
        check(empty.sizeThatFits(in: .zero), .zero, "empty zero")

        let intrinsic = NSHostingController(rootView: IntrinsicLeaf())
        check(intrinsic.view.intrinsicContentSize, CGSize(width: 73, height: 19), "representable ideal")
        check(intrinsic.sizeThatFits(in: CGSize(width: 525, height: 943)), CGSize(width: 525, height: 943), "representable offered")
        check(intrinsic.sizeThatFits(in: .zero), CGSize(width: 73, height: 19), "representable minimum")
        check(intrinsic.sizeThatFits(in: CGSize(width: 17, height: 23)), CGSize(width: 73, height: 23), "representable partial")

        let infinity = CGFloat.infinity
        let unconstrained = [CGSize(width: infinity, height: infinity),
                             CGSize(width: infinity, height: 100), CGSize(width: 100, height: infinity)]
        func maximum<Content: View>(_ label: String, _ content: Content, expected: [CGSize]) {
            let controller = NSHostingController(rootView: content)
            for (proposal, result) in zip(unconstrained, expected) {
                check(controller.sizeThatFits(in: proposal), result, label)
            }
        }
        maximum("native unsupported maximum", UnsupportedMaximumLeaf(), expected: unconstrained)
        maximum("horizontal unsupported maximum", HStack { UnsupportedMaximumLeaf() }, expected: unconstrained)
        maximum("vertical unsupported maximum", VStack { UnsupportedMaximumLeaf() }, expected: unconstrained)
        maximum("framed unsupported maximum", UnsupportedMaximumLeaf().frame(minWidth: 0, minHeight: 0), expected: unconstrained)
        maximum("horizontal unbounded axis", HStack { Color.clear.frame(minWidth: 40, maxWidth: .infinity, minHeight: 20, maxHeight: 50) },
                expected: [CGSize(width: infinity, height: 50), CGSize(width: infinity, height: 50), CGSize(width: 100, height: 50)])
        maximum("vertical unbounded axis", VStack { Color.clear.frame(minWidth: 40, maxWidth: 100, minHeight: 20, maxHeight: .infinity) },
                expected: [CGSize(width: 100, height: infinity), CGSize(width: 100, height: 100), CGSize(width: 100, height: infinity)])
        maximum("native grid maximum", LazyVGrid(columns: [GridItem(.flexible())]) { Color.clear.frame(width: 12, height: 7) },
                expected: [.zero, .zero, CGSize(width: 100, height: 7)])
        maximum("genuine zero maximum", Color.clear.frame(width: 0, height: 0), expected: [.zero, .zero, .zero])

        let mixedHorizontal = NSHostingController(rootView: HStack(spacing: 0) {
            UnsupportedFlexibleLeaf(vertical: false)
            Color.clear.frame(minWidth: 60, maxWidth: 100, minHeight: 20, maxHeight: 20)
        })
        check(mixedHorizontal.sizeThatFits(in: CGSize(width: 100, height: 20)), CGSize(width: 100, height: 20), "finite mixed horizontal allocation")
        let mixedVertical = NSHostingController(rootView: VStack(spacing: 0) {
            UnsupportedFlexibleLeaf(vertical: true)
            Color.clear.frame(minWidth: 20, maxWidth: 20, minHeight: 60, maxHeight: 100)
        })
        check(mixedVertical.sizeThatFits(in: CGSize(width: 20, height: 100)), CGSize(width: 20, height: 100), "finite mixed vertical allocation")

        weak var releasedHost: NSViewController?
        autoreleasepool {
            let owned = NSHostingController(rootView: Color.clear.frame(width: 31, height: 17))
            releasedHost = owned
            check(owned.view.fittingSize, CGSize(width: 31, height: 17), "owned closure")
        }
        precondition(releasedHost == nil, "hosting measurement closure must not retain its controller")
        fputs("HOSTING SIZING PASS\n", stderr)
        fflush(stderr)
    }
}
