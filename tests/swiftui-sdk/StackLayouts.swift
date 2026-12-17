import AppKit
import SwiftUI

private final class Box {
    var view: NSView?
}

private struct Block: NSViewRepresentable {
    let box: Box
    let size: CGSize
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: CGRect(origin: .zero, size: size))
        box.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? { size }
}

@MainActor private func frames<Content: View>(_ content: Content, _ boxes: [Box]) -> [CGRect] {
    let host = NSHostingController(rootView: content)
    let container = host.view
    container.setFrameSize(CGSize(width: 400, height: 300))
    container.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    return boxes.map { $0.view!.convert($0.view!.bounds, to: container) }
}

@ViewBuilder private func blocks(_ a: Box, _ b: Box) -> some View {
    Block(box: a, size: CGSize(width: 50, height: 40))
    Block(box: b, size: CGSize(width: 30, height: 20))
}

@main private struct Main {
    @MainActor static func main() {
        fputs("STACK LAYOUTS ENTER\n", stderr)
        _ = NSApplication.shared
        let a = Box(), b = Box()

        let horizontal = HStackLayout(alignment: .top, spacing: 10)
        precondition(horizontal.alignment == .top && horizontal.spacing == 10)
        precondition(HStackLayout.layoutProperties.stackOrientation == .horizontal)
        precondition(VStackLayout.layoutProperties.stackOrientation == .vertical)

        let h = frames(horizontal { blocks(a, b) }
            .frame(width: 400, height: 300, alignment: .topLeading), [a, b])
        precondition(h[0].size == CGSize(width: 50, height: 40) && h[1].size == CGSize(width: 30, height: 20), "hstack sizes \(h)")
        precondition(h[1].minX - h[0].maxX == 10, "hstack spacing \(h)")
        precondition(abs(h[0].minY - h[1].minY) < 0.5 || abs(h[0].maxY - h[1].maxY) < 0.5, "hstack top alignment \(h)")

        let v = frames(VStackLayout(alignment: .leading, spacing: 4) { blocks(a, b) }
            .frame(width: 400, height: 300, alignment: .topLeading), [a, b])
        precondition(v[0].size == CGSize(width: 50, height: 40) && v[1].size == CGSize(width: 30, height: 20), "vstack sizes \(v)")
        precondition(v[0].minX == v[1].minX, "vstack leading alignment \(v)")
        precondition(min(abs(v[1].minY - v[0].maxY), abs(v[0].minY - v[1].maxY)) == 4, "vstack spacing \(v)")

        let z = frames(ZStackLayout(alignment: .center) { blocks(a, b) }, [a, b])
        precondition(z[0].midX == z[1].midX && z[0].midY == z[1].midY, "zstack center alignment \(z)")

        fputs("STACK LAYOUTS PASS\n", stderr)
    }
}
