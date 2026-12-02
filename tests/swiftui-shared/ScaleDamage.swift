import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@MainActor private final class DamageView: NSView {
    var value = 0
}

private struct DamageContent: NSViewControllerRepresentable {
    let value: Int

    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = DamageView(frame: CGRect(x: 0, y: 0, width: 80, height: 40))
        return controller
    }

    func updateNSViewController(_ controller: NSViewController, context: Context) {
        let view = controller.view as! DamageView
        if view.value != value {
            view.value = value
            view.needsDisplay = true
        }
    }
}

@main private struct ScaleDamageProbe {
    @MainActor static func main() {
        _ = NSApplication.shared
        func content(_ scale: CGFloat, value: Int = 0) -> some View {
            DamageContent(value: value).scaleEffect(scale)
        }
        func find(_ view: NSView) -> DamageView? {
            (view as? DamageView) ?? view.subviews.lazy.compactMap(find).first
        }

        let host = NSHostingController(rootView: content(0.5))
        host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
        let child = find(host.view)!
        let surface = child.superview!
        let container = surface.superview!

        func clearDamage() {
            child.needsDisplay = false
            surface.needsDisplay = false
            container.needsDisplay = false
        }
        func unchanged(_ scale: CGFloat, value: Int = 0) {
            clearDamage()
            let frame = surface.frame
            let bounds = surface.bounds
            host.rootView = content(scale, value: value)
            precondition(!child.needsDisplay, "Unchanged scale must not redraw unchanged content")
            precondition(!surface.needsDisplay && !container.needsDisplay)
            precondition(surface.frame == frame && surface.bounds == bounds)
            precondition(find(host.view) === child)
        }

        unchanged(0.5)
        host.rootView = content(0.75)
        precondition(child.needsDisplay && container.needsDisplay, "Scaling must erase the old position")
        unchanged(0.75)

        host.rootView = content(-0.75)
        precondition(child.needsDisplay && container.needsDisplay, "Mirroring changes rendered geometry")
        unchanged(-0.75)

        host.rootView = content(-0.75, value: 1)
        precondition(child.needsDisplay && child.value == 1, "Content damage must survive stable geometry")
        unchanged(-0.75, value: 1)

        host.rootView = content(0)
        precondition(surface.isHidden && container.needsDisplay)
        clearDamage()
        host.rootView = content(0)
        precondition(!child.needsDisplay && !container.needsDisplay)
        host.rootView = content(0.5)
        precondition(!surface.isHidden && child.needsDisplay && container.needsDisplay)
        unchanged(0.5)

        host.view.frame.size = CGSize(width: 240, height: 120)
        precondition(child.needsDisplay && container.needsDisplay)
        precondition(surface.frame.size == CGSize(width: 120, height: 60))
        print("SCALE DAMAGE stable positive/negative, movement, content, hide/show and resize PASS")
    }
}
