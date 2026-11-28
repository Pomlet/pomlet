@testable import SwiftUI
import AppKit

@MainActor private final class Owner {
    var created = 0
    var dismantled = 0
    var updates: [CGSize] = []
    var colors: [Color?] = []
    var values: [Int] = []
    var onUpdate: (() -> Void)?
}
@MainActor private final class ProbeController: NSViewController {
    override func loadView() { view = NSView(frame: .zero) }
}
private struct ProbeContent: NSViewControllerRepresentable {
    let owner: Owner
    let size: CGSize
    var value: Int = 1

    func makeCoordinator() -> Owner { owner }
    func makeNSViewController(context: Context) -> ProbeController {
        owner.created += 1
        return ProbeController()
    }
    func updateNSViewController(_ controller: ProbeController, context: Context) {
        owner.updates.append(size)
        owner.colors.append(context.environment.foregroundColor)
        owner.values.append(value)
        let action = owner.onUpdate
        owner.onUpdate = nil
        action?()
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: ProbeController, context: Context) -> CGSize? { size }
    static func dismantleNSViewController(_ controller: ProbeController, coordinator: Owner) { coordinator.dismantled += 1 }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            var environment = EnvironmentValues()
            environment.foregroundColor = .red
            let mount = NativeEnvironmentScope.withValue(environment) {
                HostedControllerMount(NativeGeometryContent { geometry in ProbeContent(owner: owner, size: geometry.size) })
            }
            let container = mount.controller.view
            for (proposal, expected) in [
                (ProposedViewSize(width: nil, height: nil), CGSize(width: 10, height: 10)),
                (ProposedViewSize(width: 0, height: 0), .zero),
                (ProposedViewSize(width: CGFloat.infinity, height: CGFloat.infinity), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)),
                (ProposedViewSize(width: 320, height: 240), CGSize(width: 320, height: 240)),
                (ProposedViewSize(width: nil, height: 240), CGSize(width: 10, height: 240)),
                (ProposedViewSize(width: 320, height: nil), CGSize(width: 320, height: 10)),
                (ProposedViewSize(width: 1064, height: 810), CGSize(width: 1064, height: 810)),
                (ProposedViewSize(width: 1064, height: 943), CGSize(width: 1064, height: 943))
            ] { precondition(mount.measure(proposal) == expected) }
            let child = container.subviews[0]
            for size in [CGSize(width: 640, height: 480), CGSize(width: 580, height: 672), CGSize(width: 525, height: 966), CGSize(width: 1064, height: 810), CGSize(width: 1064, height: 943)] {
                container.frame = CGRect(origin: .zero, size: size)
                precondition(owner.updates.last == size && child.frame == CGRect(origin: .zero, size: size))
                precondition(container.subviews[0] === child && owner.created == 1 && owner.dismantled == 0)
                precondition(owner.colors.last! == .red, "resize preserves captured environment")
            }
            let count = owner.updates.count
            container.frame = container.frame
            precondition(owner.updates.count == count, "same bounds do not recreate geometry content")
            environment.foregroundColor = .blue
            NativeEnvironmentScope.withValue(environment) {
                mount.update(NativeGeometryContent { geometry in ProbeContent(owner: owner, size: geometry.size, value: 2) })
            }
            precondition(owner.values.last == 2 && owner.colors.last! == .blue && owner.created == 1)
            let controller = mount.controller as! NativeGeometryController<ProbeContent>
            owner.onUpdate = { [weak controller] in
                controller?.update { geometry in ProbeContent(owner: owner, size: geometry.size, value: 4) }
            }
            controller.update { geometry in ProbeContent(owner: owner, size: geometry.size, value: 3) }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
            precondition(owner.values.last == 4 && owner.created == 1, "reentrant update keeps same child")
            mount.dismantle()
            precondition(container.subviews.isEmpty && owner.dismantled == 1)
        }
        precondition(released == nil, "geometry closure/coordinator release")

        let owner = Owner()
        let controller = NativeGeometryController<ProbeContent>(nibName: nil, bundle: nil)
        owner.onUpdate = { [weak controller] in
            controller?.update { geometry in ProbeContent(owner: owner, size: geometry.size, value: 7) }
        }
        controller.update { geometry in ProbeContent(owner: owner, size: geometry.size, value: 6) }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
        fputs("GEOMETRY REENTRANT INITIAL created=\(owner.created) dismantled=\(owner.dismantled) value=\(String(describing: owner.values.last))\n", stderr)
        precondition(owner.created == 1 && owner.dismantled == 0 && owner.values.last == 7, "initial update must adopt new mount before deferred refresh")
        controller.dismantle()
        precondition(owner.dismantled == 1)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [], backing: .buffered, defer: true)
        let placed = NSView(frame: CGRect(x: 20, y: 10, width: 50, height: 30))
        window.contentView!.addSubview(placed)
        let proxy = GeometryProxy(bounds: placed.bounds, view: placed)
        precondition(proxy.frame(in: .local) == CGRect(x: 0, y: 0, width: 50, height: 30))
        precondition(proxy.frame(in: .global) == CGRect(x: 20, y: 60, width: 50, height: 30), "global frames have a top-left origin")
        precondition(proxy.frame(in: .named("missing")) == proxy.frame(in: .global))
        precondition(Alignment.bottom == Alignment(horizontal: .center, vertical: .bottom))
        fputs("GEOMETRY READER PROPOSALS, RESIZE, IDENTITY, ENVIRONMENT, REENTRANCY, FRAMES AND ARC PASS\n", stderr)
    }
}
