import SwiftUI
import AppKit
import Foundation

@MainActor private final class DamageProbe: NSView {
    private(set) var displayRequests = 0

    override var needsDisplay: Bool {
        get { super.needsDisplay }
        set {
            if newValue { displayRequests += 1 }
            super.needsDisplay = newValue
        }
    }

    // Exercise the same ancestor invalidation route as a rendered shadow group,
    // without drawing, allocating a backing image, or opening a window.
    @objc(_darlingRenderedSubtreeImage) func renderedImage() -> CGImage? { nil }
    @objc(_darlingRenderedSubtreeBounds) func renderedBounds() -> CGRect { bounds }

    func resetRequests() { displayRequests = 0 }
}

private final class SharedGeometry: @unchecked Sendable {
    var inset: CGFloat = 0
}

private struct ReferenceShape: Shape {
    let geometry: SharedGeometry

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: geometry.inset, dy: geometry.inset))
    }
}

@main private struct NativeClipIdleProbe {
    @MainActor private static func clip(in view: NSView) -> NSView? {
        if view.responds(to: NSSelectorFromString("_darlingClippingPath")) { return view }
        for child in view.subviews {
            if let found = clip(in: child) { return found }
        }
        return nil
    }

    @MainActor private static func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField { return field }
        for child in view.subviews {
            if let found = textField(in: child) { return found }
        }
        return nil
    }

    @MainActor private static func clearDamage(_ view: NSView) {
        view.needsDisplay = false
        for child in view.subviews { clearDamage(child) }
    }

    @MainActor private static func clippingPath(_ view: NSView) -> CGPath {
        let selector = NSSelectorFromString("_darlingClippingPath")
        typealias Getter = @convention(c) (AnyObject, Selector) -> Unmanaged<CGPath>?
        let getter = unsafeBitCast(view.method(for: selector), to: Getter.self)
        guard let path = getter(view, selector)?.takeUnretainedValue() else {
            fatalError("Clip path missing")
        }
        return path
    }

    @MainActor private static func checkOwned<S: Shape>(_ shape: S, name: String) {
        func root(_ text: String, style: FillStyle = FillStyle()) -> some View {
            Text(verbatim: text).clipShape(shape, style: style)
        }

        let host = NSHostingController(rootView: root("steady"))
        let damage = DamageProbe(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        host.view.frame = damage.bounds
        damage.addSubview(host.view)
        host.rootView = root("steady")
        guard let container = clip(in: host.view), let field = textField(in: container) else {
            fatalError("\(name): native clip and text missing")
        }

        for _ in 0..<8 {
            clearDamage(damage)
            damage.resetRequests()
            host.rootView = root("steady")
            precondition(clip(in: host.view) === container, "\(name): preserve clip identity")
            precondition(!container.needsDisplay, "\(name): unchanged clip should remain clean")
            precondition(damage.displayRequests == 0, "\(name): unchanged clip must not dirty its rendered ancestor")
        }

        clearDamage(damage)
        damage.resetRequests()
        host.rootView = root("changed child")
        precondition(field.stringValue == "changed child" && field.needsDisplay,
                     "\(name): real child update must survive")
        precondition(damage.displayRequests > 0, "\(name): child damage must reach rendered ancestor")

        for style in [FillStyle(eoFill: true), FillStyle(eoFill: true, antialiased: false)] {
            clearDamage(damage)
            damage.resetRequests()
            host.rootView = root("changed child", style: style)
            precondition(container.needsDisplay && damage.displayRequests > 0,
                         "\(name): changed fill style must invalidate")
        }

        clearDamage(damage)
        damage.resetRequests()
        container.frame.size.width += 20
        precondition(container.needsDisplay && damage.displayRequests > 0,
                     "\(name): resize must invalidate without a root update")
        print("NativeClipIdle \(name) stable, style, resize and child damage PASS")
    }

    @MainActor private static func checkGeometryAndFutureBounds() {
        func root(_ radius: CGFloat) -> some View {
            Text(verbatim: "steady").clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
        }

        let host = NSHostingController(rootView: root(40))
        host.view.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        host.rootView = root(40)
        guard let container = clip(in: host.view) else { fatalError("Rounded clip missing") }

        clearDamage(host.view)
        host.rootView = root(80)
        precondition(!container.needsDisplay, "Clamped equal geometry should remain clean")
        container.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        precondition(Path(clippingPath(container)) == RoundedRectangle(cornerRadius: 80, style: .circular).path(in: container.bounds),
                     "Resize must use the most recently supplied shape closure")

        host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        host.rootView = root(80)
        clearDamage(host.view)
        host.rootView = root(20)
        precondition(container.needsDisplay, "Changed corner geometry must invalidate")
        precondition(Path(clippingPath(container)) == RoundedRectangle(cornerRadius: 20, style: .circular).path(in: container.bounds),
                     "Changed geometry must replace clipping path")
        container.bounds.origin = CGPoint(x: 7, y: 9)
        clearDamage(host.view)
        host.rootView = root(20)
        precondition(container.needsDisplay, "Changed bounds origin must invalidate")
        print("NativeClipIdle changed geometry and future bounds closure PASS")
    }

    @MainActor private static func checkReferenceShape() {
        let geometry = SharedGeometry()
        func root() -> some View { Text(verbatim: "steady").clipShape(ReferenceShape(geometry: geometry)) }
        let host = NSHostingController(rootView: root())
        host.view.frame = CGRect(x: 0, y: 0, width: 160, height: 80)
        host.rootView = root()
        guard let container = clip(in: host.view) else { fatalError("Custom clip missing") }

        clearDamage(host.view)
        host.rootView = root()
        precondition(container.needsDisplay, "Custom shapes must retain conservative redraw")
        clearDamage(host.view)
        geometry.inset = 12
        host.rootView = root()
        precondition(container.needsDisplay, "Shared mutable geometry must invalidate")
        precondition(Path(clippingPath(container)) == ReferenceShape(geometry: geometry).path(in: container.bounds))
        print("NativeClipIdle custom shared mutable geometry PASS")
    }

    @MainActor static func main() {
        checkOwned(Rectangle(), name: "Rectangle")
        checkOwned(RoundedRectangle(cornerRadius: 8), name: "RoundedRectangle")
        checkOwned(Capsule(), name: "Capsule")
        checkOwned(UnevenRoundedRectangle(topLeadingRadius: 8), name: "UnevenRoundedRectangle")
        checkGeometryAndFutureBounds()
        checkReferenceShape()
        print("NativeClipIdle ALL PASS")
    }
}
