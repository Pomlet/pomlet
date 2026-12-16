import SwiftUI
import AppKit

// Circle and inset shapes, strokeBorder and fill shape views, materials, opacity, half-turn rotation,
// compositing groups and layout priority all host their content.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func host<V: View>(_ root: V) -> NSView {
    let host = NSHostingController(rootView: root)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 100, height: 60)
    host.view.layoutSubtreeIfNeeded()
    return host.view
}

// Shapes draw in the runtime's own view class.
@MainActor private func shapes<V: View>(_ root: V) -> [NSView] {
    func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
    return all(host(root)).filter { NSStringFromClass(type(of: $0)).contains("NativeShapeView") }
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared

        precondition(Circle().path(in: CGRect(x: 0, y: 0, width: 100, height: 60)).boundingRect == CGRect(x: 20, y: 0, width: 60, height: 60))
        precondition(Circle().inset(by: 5).path(in: CGRect(x: 0, y: 0, width: 60, height: 60)).boundingRect == CGRect(x: 5, y: 5, width: 50, height: 50))
        precondition(Rectangle().inset(by: 2).path(in: CGRect(x: 0, y: 0, width: 10, height: 10)).boundingRect == CGRect(x: 2, y: 2, width: 6, height: 6))
        precondition(Angle(degrees: 180).radians == .pi && Angle.radians(1) > .zero)

        let border: StrokeBorderShapeView<Circle, Color, EmptyView> = Circle().strokeBorder(Color.red, lineWidth: 4)
        precondition(border.strokeStyle.lineWidth == 4 && shapes(border).count == 1)
        let filled: FillShapeView<Capsule, Color, _ShapeView<Capsule, Color>> = Capsule().fill(Color.blue).fill(Color.red)
        precondition(shapes(filled).count == 2)
        precondition(shapes(Rectangle().fill(Material.regular)).count == 1)
        precondition(shapes(Circle()).count == 1)

        let translucent = host(Text("faded").opacity(0.25))
        precondition(views(NSTextField.self, in: translucent).count == 1)
        var alphas: [CGFloat] = []
        func collect(_ view: NSView) { alphas.append(view.alphaValue); view.subviews.forEach(collect) }
        collect(translucent)
        precondition(alphas.contains(0.25))

        precondition(views(NSTextField.self, in: host(Text("turned").rotationEffect(.degrees(180)))).count == 1)
        precondition(views(NSTextField.self, in: host(Text("tilted").rotationEffect(.degrees(30)))).count == 1)
        precondition(views(NSTextField.self, in: host(Text("group").compositingGroup().layoutPriority(1))).count == 1)
        print("shapes, shape views, materials and effects: PASS")
    }
}
