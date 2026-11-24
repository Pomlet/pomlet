import SwiftUI
import AppKit
import Foundation

@MainActor private final class ShapeDamageProbe: NSView {
    private(set) var displayRequests = 0

    override var needsDisplay: Bool {
        get { super.needsDisplay }
        set {
            if newValue { displayRequests += 1 }
            super.needsDisplay = newValue
        }
    }

    @objc(_darlingRenderedSubtreeImage) func renderedImage() -> CGImage? { nil }
    @objc(_darlingRenderedSubtreeBounds) func renderedBounds() -> CGRect { bounds }

    func resetRequests() { displayRequests = 0 }
}

private final class ShapeGeometry: @unchecked Sendable {
    var inset: CGFloat = 0
}

private struct SharedShape: Shape {
    let geometry: ShapeGeometry
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: geometry.inset, dy: geometry.inset)) }
}


private final class ChangingNativeColor: NSColor, @unchecked Sendable {
    var red: CGFloat = 0.2
    var resolves = 0
    var pattern: NSColor?
    override var cgColor: CGColor {
        resolves += 1
        if let pattern { return pattern.cgColor }
        return CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                       components: [red, 0.4, 0.6, 1])!
    }
    override var alphaComponent: CGFloat { 1 }
    override func withAlphaComponent(_ alpha: CGFloat) -> NSColor {
        if let pattern { return pattern.withAlphaComponent(alpha) }
        return NSColor(srgbRed: red, green: 0.4, blue: 0.6, alpha: alpha)
    }
    override func usingColorSpace(_ space: NSColorSpace) -> NSColor? {
        NSColor(srgbRed: red, green: 0.4, blue: 0.6, alpha: 1)
    }
}

@main private struct NativeShapeIdleProbe {
    @MainActor private static func leaf<V: View>(_ host: NSHostingController<V>) -> NSView {
        precondition(host.view.subviews.count == 1, "Direct shape must mount one native leaf")
        return host.view.subviews[0]
    }

    @MainActor private static func clear(_ view: NSView) {
        view.needsDisplay = false
        for child in view.subviews { clear(child) }
    }

    @MainActor private static func checkOwned<S: Shape>(_ shape: S, name: String) {
        func root(_ color: Color, style: FillStyle = FillStyle()) -> some View { shape.fill(color, style: style) }
        let initial = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6, opacity: 1)
        let host = NSHostingController(rootView: root(initial))
        let ancestor = ShapeDamageProbe(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        host.view.frame = ancestor.bounds
        ancestor.addSubview(host.view)
        host.rootView = root(initial)
        let shapeView = leaf(host)

        for _ in 0..<8 {
            clear(ancestor)
            ancestor.resetRequests()
            host.rootView = root(Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6, opacity: 1))
            precondition(leaf(host) === shapeView, "\(name): preserve shape identity")
            precondition(!shapeView.needsDisplay && ancestor.displayRequests == 0,
                         "\(name): unchanged fixed shape must not dirty itself or its rendered ancestor")
        }

        let changed = Color(.sRGB, red: 0.8, green: 0.3, blue: 0.1, opacity: 0.5)
        let alpha = Color(.sRGB, red: 0.8, green: 0.3, blue: 0.1, opacity: 0.9)
        let linear = Color(.sRGBLinear, red: 0.8, green: 0.3, blue: 0.1, opacity: 0.9)
        for color in [changed, alpha, linear] {
            clear(ancestor)
            ancestor.resetRequests()
            host.rootView = root(color)
            precondition(shapeView.needsDisplay && ancestor.displayRequests > 0,
                         "\(name): changed numeric paint must invalidate")
        }

        clear(ancestor)
        host.rootView = root(linear, style: FillStyle(eoFill: true, antialiased: false))
        precondition(shapeView.needsDisplay, "\(name): changed fill style must invalidate")

        clear(ancestor)
        shapeView.frame.size.width += 20
        precondition(shapeView.needsDisplay, "\(name): resize must invalidate without a parent update")

        host.rootView = root(linear)
        shapeView.bounds.origin = CGPoint(x: 7, y: 9)
        clear(ancestor)
        host.rootView = root(linear)
        precondition(shapeView.needsDisplay, "\(name): changed bounds must invalidate")
        print("NativeShapeIdle \(name) stable, numeric paint, style and bounds PASS")
    }

    @MainActor private static func checkConservative<V: View>(_ root: V, name: String) {
        let host = NSHostingController(rootView: root)
        host.view.frame = CGRect(x: 0, y: 0, width: 160, height: 80)
        host.rootView = root
        func deepest(_ view: NSView) -> NSView {
            precondition(view.subviews.count <= 1)
            return view.subviews.first.map(deepest) ?? view
        }
        let shapeView = deepest(host.view)
        clear(host.view)
        host.rootView = root
        precondition(shapeView.needsDisplay, "\(name): unsupported paint or geometry must remain conservative")
        print("NativeShapeIdle \(name) conservative PASS")
    }

    @MainActor private static func alphaAtCorner(_ shape: NSView) -> UInt8 {
        let context = CGContext(data: nil, width: 200, height: 200, bitsPerComponent: 8,
                                bytesPerRow: 800, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.clear(CGRect(x: 0, y: 0, width: 200, height: 200))
        shape.displayIgnoringOpacity(shape.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
        return context.data!.assumingMemoryBound(to: UInt8.self)[(5 * 200 + 30) * 4 + 3]
    }

    @MainActor private static func checkFutureBounds() {
        let color = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        func root(_ radius: CGFloat) -> some View {
            RoundedRectangle(cornerRadius: radius, style: .circular).fill(color)
        }
        let host = NSHostingController(rootView: root(40))
        host.view.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        host.rootView = root(40)
        let shape = leaf(host)
        clear(host.view)
        host.rootView = root(80)
        precondition(!shape.needsDisplay, "Equal clamped geometry should remain clean")
        shape.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        precondition(alphaAtCorner(shape) < 10, "Resize must draw the latest radius 80, not stale radius 40")

        host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        host.rootView = root(80)
        clear(host.view)
        host.rootView = root(20)
        precondition(shape.needsDisplay && alphaAtCorner(shape) > 240,
                     "Changed geometry must invalidate and draw the new corner")
        print("NativeShapeIdle changed geometry and future bounds pixels PASS")
    }


    @MainActor private static func checkResolvedPaint<S: ShapeStyle>(_ style: S, name: String) {
        let root = Rectangle().fill(style)
        let host = NSHostingController(rootView: root)
        host.view.frame = CGRect(x: 0, y: 0, width: 160, height: 80)
        host.rootView = root
        let shape = leaf(host)
        for _ in 0..<8 {
            clear(host.view)
            host.rootView = root
            precondition(leaf(host) === shape && !shape.needsDisplay,
                         "\(name): identical resolved solid paint must stay clean")
        }
        shape.needsDisplay = true
        host.rootView = root
        precondition(shape.needsDisplay, "\(name): existing damage must remain")
        print("NativeShapeIdle \(name) resolved stable identity and damage PASS")
    }

    @MainActor private static func checkChangingNativeColor() {
        let native = ChangingNativeColor()
        let root = Rectangle().fill(Color(nsColor: native))
        let host = NSHostingController(rootView: root)
        host.view.frame = CGRect(x: 0, y: 0, width: 160, height: 80)
        host.rootView = root
        let shape = leaf(host)
        clear(host.view)
        let resolves = native.resolves
        host.rootView = root
        precondition(native.resolves > resolves && !shape.needsDisplay,
                     "Dynamic native color must resolve each unchanged callback")
        native.red = 0.8
        clear(host.view)
        host.rootView = root
        precondition(shape.needsDisplay, "Same native color object with changed RGBA must invalidate")
        clear(host.view)
        host.rootView = root
        precondition(!shape.needsDisplay, "Changed native color settles after new snapshot")
        print("NativeShapeIdle dynamic native color changes PASS")
    }


    @MainActor private static func checkRetainedNativeSources() {
        let native = ChangingNativeColor()
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 32, bitsPerPixel: 32)!
        let image = NSImage(size: CGSize(width: 8, height: 8))
        image.addRepresentation(bitmap)
        let pattern = NSColor(patternImage: image)
        precondition(pattern.cgColor.pattern != nil)
        var ticks = 0
        let root = TimelineView(AnimationTimelineSchedule(minimumInterval: 0.025)) { _ in
            ticks += 1
            return Rectangle().fill(ForegroundStyle())
        }.foregroundStyle(HierarchicalShapeStyle.secondary).foregroundStyle(Color(nsColor: native))
        let host = NSHostingController(rootView: root)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 160, height: 80),
                              styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host.view
        defer {
            window.contentView = NSView(frame: .zero)
            window.close()
        }
        func tick() {
            let previous = ticks
            let deadline = Date(timeIntervalSinceNow: 0.15)
            while ticks == previous && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.004))
            }
            precondition(ticks > previous, "Retained-environment timeline must update")
        }
        func deepest(_ view: NSView) -> NSView {
            precondition(view.subviews.count <= 1)
            return view.subviews.first.map(deepest) ?? view
        }
        tick()
        tick()
        let shape = deepest(host.view)
        clear(host.view)
        let resolves = native.resolves
        tick()
        precondition(native.resolves > resolves && !shape.needsDisplay,
                     "Retained original source must resolve every timeline tick without rebuilding the environment")
        native.pattern = pattern
        for _ in 0..<2 {
            clear(host.view)
            tick()
            precondition(shape.needsDisplay,
                         "Retained source becoming a pattern must invalidate even if attenuation lost its callback")
        }
        native.pattern = nil
        clear(host.view)
        tick()
        precondition(shape.needsDisplay, "Returning to solid must establish a fresh display snapshot")
        clear(host.view)
        tick()
        precondition(!shape.needsDisplay, "Retained source returning to stable solid settles cleanly")
        print("NativeShapeIdle retained source solid-pattern-solid timeline PASS")
    }

    @MainActor private static func checkPatterns() {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 32, bitsPerPixel: 32)!
        let image = NSImage(size: CGSize(width: 8, height: 8))
        image.addRepresentation(bitmap)
        let pattern = NSColor(patternImage: image)
        precondition(pattern.cgColor.pattern != nil)
        let color = Color(nsColor: pattern)
        checkConservative(Rectangle().fill(color), name: "pattern source")
        checkConservative(Rectangle().fill(HierarchicalShapeStyle.secondary).foregroundStyle(color),
                          name: "pattern source before hierarchical alpha")
        checkConservative(Rectangle().fill(ForegroundStyle()).foregroundStyle(HierarchicalShapeStyle.secondary).foregroundStyle(color),
                          name: "pattern source before inherited attenuation")
        let root = Rectangle().fill(color)
        let host = NSHostingController(rootView: root)
        host.view.frame = CGRect(x: 0, y: 0, width: 160, height: 80)
        host.rootView = root
        clear(host.view)
        bitmap.bitmapData![0] = 200
        host.rootView = root
        precondition(leaf(host).needsDisplay, "Mutating a pattern's backing bitmap must retain damage")
        print("NativeShapeIdle mutable pattern contents PASS")
    }

    @MainActor static func main() {
        setbuf(stdout, nil)
        _ = NSApplication.shared
        checkOwned(Rectangle(), name: "Rectangle")
        checkOwned(RoundedRectangle(cornerRadius: 8), name: "RoundedRectangle")
        checkOwned(Capsule(), name: "Capsule")
        checkOwned(UnevenRoundedRectangle(topLeadingRadius: 8), name: "UnevenRoundedRectangle")
        checkResolvedPaint(Color.white, name: "builtin white")
        checkResolvedPaint(Color(nsColor: .labelColor), name: "native color")
        checkResolvedPaint(ForegroundStyle(), name: "system foreground")
        checkChangingNativeColor()
        checkRetainedNativeSources()
        checkPatterns()
        checkConservative(Rectangle().fill(LinearGradient(colors: [Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1), Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)], startPoint: .leading, endPoint: .trailing)), name: "gradient")
        let geometry = ShapeGeometry()
        let root = SharedShape(geometry: geometry).fill(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1))
        checkConservative(root, name: "custom shape")
        let host = NSHostingController(rootView: root)
        host.view.frame = CGRect(x: 0, y: 0, width: 160, height: 80)
        clear(host.view)
        geometry.inset = 12
        host.rootView = root
        precondition(leaf(host).needsDisplay, "Custom shared mutable geometry must invalidate")
        checkFutureBounds()
        print("NativeShapeIdle ALL PASS")
    }
}
