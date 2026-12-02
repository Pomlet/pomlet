@testable import SwiftUI
import AppKit

@main private struct ShapeIdleMaskRevisionProbe {
    @MainActor static func main() {
        let content = NativeShapeContent(shape: RoundedRectangle(cornerRadius: 8),
                                        style: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1),
                                        fillStyle: FillStyle())
        let mount = HostedControllerMount(content)
        let shape = mount.controller.view as! NativeShapeView
        let container = NativeMaskContainer(frame: CGRect(x: 0, y: 0, width: 48, height: 40))
        shape.frame = container.bounds
        container.maskView = shape
        mount.update(content)
        let pass = NSObject()
        let first = container.maskImage(in: pass)!
        precondition(container.maskImage(in: pass) === first, "Unchanged same-pass requests must reuse the raster")

        let revision = shape.rasterRevision
        shape.needsDisplay = false
        mount.update(content)
        precondition(!shape.needsDisplay, "Identical fixed shape should not request a display")
        precondition(shape.rasterRevision != revision, "Display suppression must retain conservative raster invalidation")
        let updated = container.maskImage(in: pass)!
        precondition(updated !== first, "A shape update must still invalidate the existing same-pass mask image")
        precondition(container.maskImage(in: pass) === updated)
        precondition(CFEqual(first.dataProvider!.data!, updated.dataProvider!.data!),
                     "Identical shape update must preserve mask pixels")

        shape.paint = .solid(.black)
        shape.needsDisplay = false
        mount.update(content)
        precondition(shape.needsDisplay, "Restoring directly mutated paint must request a display")
        let restored = container.maskImage(in: pass)!
        precondition(CFEqual(first.dataProvider!.data!, restored.dataProvider!.data!))

        mount.dismantle()

        // An app's own shape keeps its pixels too while its path stays the same.
        let wedge = NativeShapeContent(shape: Wedge(end: 0.25), style: Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1),
                                       fillStyle: FillStyle())
        let wedgeMount = HostedControllerMount(wedge)
        let wedgeView = wedgeMount.controller.view as! NativeShapeView
        wedgeView.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
        wedgeMount.update(wedge)
        wedgeView.needsDisplay = false
        wedgeMount.update(wedge)
        precondition(!wedgeView.needsDisplay, "An unchanged custom shape should not request a display")
        wedgeMount.update(NativeShapeContent(shape: Wedge(end: 0.5), style: wedge.style, fillStyle: FillStyle()))
        precondition(wedgeView.needsDisplay, "A custom shape whose path changed must request a display")
        wedgeMount.dismantle()
        print("ShapeIdleMaskRevision conservative same-pass mask invalidation PASS")
    }
}

private struct Wedge: Shape {
    typealias AnimatableData = EmptyAnimatableData
    var end: Double
    var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    func path(in rect: CGRect) -> Path {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX + rect.width / 2 * cos(end * 2 * .pi),
                                 y: rect.midY + rect.height / 2 * sin(end * 2 * .pi)))
        path.closeSubpath()
        return Path(path)
    }
}
