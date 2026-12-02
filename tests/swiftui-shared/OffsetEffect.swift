import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@MainActor private final class OffsetDamageProbe: NSView {
    var value = 0
}

private struct OffsetDamageContent: NSViewControllerRepresentable {
    let value: Int

    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = OffsetDamageProbe(frame: CGRect(x: 0, y: 0, width: 80, height: 40))
        return controller
    }

    func updateNSViewController(_ controller: NSViewController, context: Context) {
        let probe = controller.view as! OffsetDamageProbe
        if probe.value != value {
            probe.value = value
            probe.needsDisplay = true
        }
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("OFFSET ENTER\n", stderr)
        fflush(stderr)
        var effect = _OffsetEffect(offset: CGSize(width: 20, height: 15))
        precondition(MemoryLayout<_OffsetEffect>.size == 16)
        let projection = effect.effectValue(size: CGSize(width: 300, height: 200))
        precondition(projection.m11 == 1 && projection.m22 == 1 && projection.m31 == 20 && projection.m32 == 15)
        effect.animatableData = AnimatablePair(-12, 9)
        precondition(effect.offset == CGSize(width: -12, height: 9))
        precondition(effect == _OffsetEffect(offset: CGSize(width: -12, height: 9)))
        func content(_ text: String, _ offset: CGSize) -> some View { Text(verbatim: text).offset(offset) }
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let host = NSHostingController(rootView: content("offset child", CGSize(width: 20, height: 15)))
        let field = fields(host.view).first!
        let container = field.superview!
        let originalBounds = container.bounds
        precondition(field.frame.origin.x == 20 && field.frame.origin.y == (container.isFlipped ? 15 : -15))
        precondition(field.frame.size == originalBounds.size && field.stringValue == "offset child")
        host.rootView = content("updated offset child", CGSize(width: -12, height: 9))
        precondition(fields(host.view).first === field && field.stringValue == "updated offset child")
        precondition(container.bounds == originalBounds)
        precondition(field.frame.origin.x == -12 && field.frame.origin.y == (container.isFlipped ? 9 : -9))
        host.rootView = content("zero offset", .zero)
        precondition(fields(host.view).first === field && field.frame == container.bounds)

        func damageContent(_ value: Int, _ x: CGFloat) -> some View {
            OffsetDamageContent(value: value).offset(x: x)
        }
        func probes(_ view: NSView) -> [OffsetDamageProbe] {
            (view as? OffsetDamageProbe).map { [$0] } ?? view.subviews.flatMap(probes)
        }
        let damageHost = NSHostingController(rootView: damageContent(0, 5))
        let probe = probes(damageHost.view).first!
        let offsetContainer = probe.superview!
        probe.needsDisplay = false
        offsetContainer.needsDisplay = false
        damageHost.rootView = damageContent(0, 5)
        precondition(!probe.needsDisplay, "Unchanged offset must not invalidate unchanged content")
        precondition(!offsetContainer.needsDisplay)
        damageHost.rootView = damageContent(0, 10)
        precondition(probe.needsDisplay && probe.frame.origin.x == 10)
        precondition(offsetContainer.needsDisplay, "Movement must erase the previous position")
        probe.needsDisplay = false
        damageHost.rootView = damageContent(1, 10)
        precondition(probe.needsDisplay && probe.value == 1)
        precondition(probes(damageHost.view).first === probe)
        fputs("PASS SDK OffsetEffect metadata/animation/translation, native positive/negative/zero movement, unchanged layout and child identity\n", stderr)
        fflush(stderr)
    }
}
