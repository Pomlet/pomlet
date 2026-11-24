import AppKit
import SwiftUI

@MainActor private final class Observed {
    weak var view: NSView?
}
private struct Leaf: NSViewControllerRepresentable {
    let observed: Observed
    let height: CGFloat
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 169, height: 30))
        observed.view = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NSViewController, context: Context) -> CGSize? {
        CGSize(width: 169, height: height)
    }
}
@MainActor private func root(_ effect: Int, observed: Observed, height: CGFloat) -> some View {
    let leaf = Leaf(observed: observed, height: height)
    let transformed: AnyView
    switch effect {
    case 1: transformed = AnyView(leaf.offset(x: 0, y: 0))
    case 2: transformed = AnyView(leaf.scaleEffect(1))
    case 3: transformed = AnyView(leaf.scaleEffect(0.5))
    default: transformed = AnyView(leaf)
    }
    return ForEach([0], id: \.self) { _ in
        transformed.frame(maxWidth: .infinity)
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for effect in 0...3 {
            let observed = Observed()
            let host = NSHostingController(rootView: root(effect, observed: observed, height: 30))
            host.view.frame = CGRect(x: 0, y: 0, width: 580, height: 672)
            host.view.layoutSubtreeIfNeeded()
            let identity = ObjectIdentifier(observed.view!)
            print("VISUAL EFFECT", effect, "leaf-frame", observed.view!.frame)
            precondition(observed.view!.frame.size == CGSize(width: 169, height: 30), "visual effect must preserve layout size")
            host.rootView = root(effect, observed: observed, height: 44)
            host.view.frame.size = CGSize(width: 400, height: 500)
            host.view.layoutSubtreeIfNeeded()
            precondition(ObjectIdentifier(observed.view!) == identity, "same representable must preserve mounted identity")
            precondition(observed.view!.frame.size == CGSize(width: 169, height: 44), "updated size and resize must propagate")
            fflush(stdout)
            withExtendedLifetime(host) {}
        }
        print("VISUAL EFFECT MEASUREMENT SDK PASS")
    }
}
