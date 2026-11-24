@testable import SwiftUI
import AppKit

private final class Owner {
    var made = 0
    var dismantled = 0
    var offered: ProposedViewSize?
    var colors: [Color?] = []
    weak var child: NSView?
}
@MainActor private final class Marker: NSView {
    override func draw(_ dirtyRect: NSRect) { NSColor.red.setFill(); NSBezierPath(rect: bounds).fill() }
}
private struct Probe: NSViewControllerRepresentable {
    let owner: Owner
    let flexible: Bool
    func makeCoordinator() -> Owner { owner }
    func makeNSViewController(context: Context) -> NSViewController {
        owner.made += 1
        let controller = NSViewController()
        controller.view = Marker(frame: .zero)
        owner.child = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) { owner.colors.append(context.environment.foregroundColor) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        owner.offered = proposal
        return flexible ? CGSize(width: proposal.width ?? 20, height: proposal.height ?? 30) : CGSize(width: 20, height: 30)
    }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Owner) { coordinator.dismantled += 1 }
}
@MainActor private func padded(_ content: Probe, label: String) -> AnyView {
    switch label {
    case "default": return AnyView(content.padding())
    case "all5": return AnyView(content.padding(5))
    case "leading5": return AnyView(content.padding(.leading, 5))
    case "top5": return AnyView(content.padding(.top, 5))
    case "none5": return AnyView(content.padding([], 5))
    case "negative": return AnyView(content.padding(-6))
    case "largeNegative": return AnyView(content.padding(-30))
    default: return AnyView(content.padding(EdgeInsets(top: -4, leading: -2, bottom: 6, trailing: 10)))
    }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let proposals = [ProposedViewSize(width: nil, height: nil), ProposedViewSize(width: 0, height: 0),
                         ProposedViewSize(width: 100, height: 80), ProposedViewSize(width: 0, height: nil),
                         ProposedViewSize(width: nil, height: 0), ProposedViewSize(width: CGFloat.infinity, height: CGFloat.infinity)]
        // Values captured from the native SDK oracle, including fixed-child overflow and negative lengths.
        let oracle: [(Bool, String, [CGSize], [(CGFloat?, CGFloat?)]?)] = [
            (false, "default", [CGSize(width: 52.0, height: 62.0), CGSize(width: 52.0, height: 62.0), CGSize(width: 52.0, height: 62.0), CGSize(width: 52.0, height: 62.0), CGSize(width: 52.0, height: 62.0), CGSize(width: 52.0, height: 62.0)], nil),
            (false, "all5", [CGSize(width: 30.0, height: 40.0), CGSize(width: 30.0, height: 40.0), CGSize(width: 30.0, height: 40.0), CGSize(width: 30.0, height: 40.0), CGSize(width: 30.0, height: 40.0), CGSize(width: 30.0, height: 40.0)], nil),
            (false, "leading5", [CGSize(width: 25.0, height: 30.0), CGSize(width: 25.0, height: 30.0), CGSize(width: 25.0, height: 30.0), CGSize(width: 25.0, height: 30.0), CGSize(width: 25.0, height: 30.0), CGSize(width: 25.0, height: 30.0)], nil),
            (false, "top5", [CGSize(width: 20.0, height: 35.0), CGSize(width: 20.0, height: 35.0), CGSize(width: 20.0, height: 35.0), CGSize(width: 20.0, height: 35.0), CGSize(width: 20.0, height: 35.0), CGSize(width: 20.0, height: 35.0)], nil),
            (false, "none5", [CGSize(width: 20.0, height: 30.0), CGSize(width: 20.0, height: 30.0), CGSize(width: 20.0, height: 30.0), CGSize(width: 20.0, height: 30.0), CGSize(width: 20.0, height: 30.0), CGSize(width: 20.0, height: 30.0)], nil),
            (false, "negative", [CGSize(width: 8.0, height: 18.0), CGSize(width: 8.0, height: 18.0), CGSize(width: 8.0, height: 18.0), CGSize(width: 8.0, height: 18.0), CGSize(width: 8.0, height: 18.0), CGSize(width: 8.0, height: 18.0)], nil),
            (false, "largeNegative", [CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0)], nil),
            (false, "asymmetric", [CGSize(width: 28.0, height: 32.0), CGSize(width: 28.0, height: 32.0), CGSize(width: 28.0, height: 32.0), CGSize(width: 28.0, height: 32.0), CGSize(width: 28.0, height: 32.0), CGSize(width: 28.0, height: 32.0)], nil),
            (true, "default", [CGSize(width: 52.0, height: 62.0), CGSize(width: 32.0, height: 32.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 32.0, height: 62.0), CGSize(width: 52.0, height: 32.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (0.0, 0.0), (68.0, 48.0), (0.0, nil), (nil, 0.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "all5", [CGSize(width: 30.0, height: 40.0), CGSize(width: 10.0, height: 10.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 10.0, height: 40.0), CGSize(width: 30.0, height: 10.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (0.0, 0.0), (90.0, 70.0), (0.0, nil), (nil, 0.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "leading5", [CGSize(width: 25.0, height: 30.0), CGSize(width: 5.0, height: 0.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 5.0, height: 30.0), CGSize(width: 25.0, height: 0.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (0.0, 0.0), (95.0, 80.0), (0.0, nil), (nil, 0.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "top5", [CGSize(width: 20.0, height: 35.0), CGSize(width: 0.0, height: 5.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 0.0, height: 35.0), CGSize(width: 20.0, height: 5.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (0.0, 0.0), (100.0, 75.0), (0.0, nil), (nil, 0.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "none5", [CGSize(width: 20.0, height: 30.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 0.0, height: 30.0), CGSize(width: 20.0, height: 0.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (0.0, 0.0), (100.0, 80.0), (0.0, nil), (nil, 0.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "negative", [CGSize(width: 8.0, height: 18.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 0.0, height: 18.0), CGSize(width: 8.0, height: 0.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (12.0, 12.0), (112.0, 92.0), (12.0, nil), (nil, 12.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "largeNegative", [CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 0.0, height: 0.0), CGSize(width: 0.0, height: 0.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (60.0, 60.0), (160.0, 140.0), (60.0, nil), (nil, 60.0), (CGFloat.infinity, CGFloat.infinity)]),
            (true, "asymmetric", [CGSize(width: 28.0, height: 32.0), CGSize(width: 8.0, height: 2.0), CGSize(width: 100.0, height: 80.0), CGSize(width: 8.0, height: 32.0), CGSize(width: 28.0, height: 2.0), CGSize(width: CGFloat.infinity, height: CGFloat.infinity)], [(nil, nil), (0.0, 0.0), (92.0, 78.0), (0.0, nil), (nil, 0.0), (CGFloat.infinity, CGFloat.infinity)]),
        ]
        for (flexible, label, expected, childProposals) in oracle {
            let owner = Owner()
            let native = nativeControllerContent(padded(Probe(owner: owner, flexible: flexible), label: label))!
            let mount = HostedControllerMount(native)
            for index in proposals.indices {
                let result = mount.measure(proposals[index])
                guard result == expected[index] else {
                    fputs("PADDING GEOMETRY FAIL flexible=\(flexible) \(label) proposal=\(proposals[index]) actual=\(String(describing: result)) expected=\(expected[index])\n", stderr)
                    exit(21)
                }
                if let childProposals {
                    precondition(owner.offered?.width == childProposals[index].0 && owner.offered?.height == childProposals[index].1, "native child proposal")
                }
            }
            mount.dismantle()
            precondition(owner.made == 1 && owner.dismantled == 1)
        }
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            var environment = EnvironmentValues()
            environment.foregroundColor = .red
            func content(_ insets: EdgeInsets) -> some View { Probe(owner: owner, flexible: false).padding(insets) }
            let first = content(EdgeInsets(top: 7, leading: 3, bottom: 11, trailing: 13))
            let mount = NativeEnvironmentScope.withValue(environment) { HostedControllerMount(nativeControllerContent(first)!) }
            let root = mount.controller.view
            root.frame = CGRect(x: 0, y: 0, width: 100, height: 80)
            let child = owner.child!
            func rect() -> CGRect {
                var frame = child.convert(child.bounds, to: root)
                if !root.isFlipped { frame.origin.y = root.bounds.maxY - frame.maxY }
                return frame
            }
            precondition(rect() == CGRect(x: 35, y: 23, width: 20, height: 30), "native asymmetric placement \(rect())")
            let bitmap = CGContext(data: nil, width: 100, height: 80, bitsPerComponent: 8, bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            root.displayIgnoringOpacity(root.bounds, in: NSGraphicsContext(cgContext: bitmap, flipped: false))
            let pixels = bitmap.data!.assumingMemoryBound(to: UInt8.self)
            let redCount = stride(from: 0, to: 100*80*4, by: 4).filter { pixels[$0] > 200 && pixels[$0+1] < 50 }.count
            precondition(redCount == 600, "all red child pixels paint")
            let before = owner.colors.count
            root.frame.size = CGSize(width: 120, height: 100)
            precondition(rect() == CGRect(x: 45, y: 33, width: 20, height: 30))
            precondition(owner.colors.count == before && owner.colors.last! == .red, "resize retains content and environment")
            environment.foregroundColor = .blue
            NativeEnvironmentScope.withValue(environment) {
                mount.update(nativeControllerContent(content(EdgeInsets(top: -4, leading: -2, bottom: 6, trailing: 10)))!)
            }
            precondition(rect() == CGRect(x: 44, y: 30, width: 20, height: 30), "negative padding placement")
            precondition(owner.child === child && owner.made == 1 && owner.dismantled == 0 && owner.colors.last! == .blue)
            mount.dismantle()
            precondition(root.subviews.isEmpty && owner.dismantled == 1)
        }
        precondition(released == nil, "padding coordinator and captured child release")
        fputs("PADDING96 NATIVE MEASUREMENT/PROPOSALS, PLACEMENT, PIXELS, RESIZE, IDENTITY, ENVIRONMENT AND ARC PASS\n", stderr)
    }
}
