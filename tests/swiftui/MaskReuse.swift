@testable import SwiftUI
import AppKit

@MainActor private func bytes(_ image: CGImage) -> [UInt8] {
    let data = image.dataProvider!.data!
    return Array(UnsafeBufferPointer(start: CFDataGetBytePtr(data), count: CFDataGetLength(data)))
}

@MainActor private func identities(_ images: [CGImage]) -> Int {
    Set(images.map { UInt(bitPattern: Unmanaged.passUnretained($0).toOpaque()) }).count
}

@MainActor private func request(_ container: NativeMaskContainer, _ pass: NSObject) -> CGImage {
#if MASK_PASS_CANDIDATE
    return container.maskImage(in: pass)!
#else
    return container.maskImage()!
#endif
}

@MainActor private func makeMask() -> (NativeMaskContainer, HostedControllerMount) {
    let mount = HostedControllerMount(NativeShapeContent(shape: RoundedRectangle(cornerRadius: 12), style: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1), fillStyle: FillStyle()))
    let container = NativeMaskContainer(frame: CGRect(x: 0, y: 0, width: 48, height: 40))
    mount.controller.view.frame = container.bounds
    container.maskView = mount.controller.view
    return (container, mount)
}

@MainActor private final class ReentrantMask: NSView {
    weak var container: NativeMaskContainer?
    var calls = 0
    override func draw(_ dirtyRect: NSRect) {
        calls += 1
        precondition(container?.maskImage() == nil, "partial raster must not escape")
        NSColor.white.setFill()
        NSBezierPath(rect: bounds.insetBy(dx: 4, dy: 4)).fill()
    }
}

private final class ShapeCounter: @unchecked Sendable {
    var calls = 0
    var events: [String] = []
}

private final class PaletteColor: NSColor, @unchecked Sendable {
    var value = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
    var resolutions = 0
    var onResolve: (() -> Void)?
    var events: ShapeCounter?

    override func encode(with coder: NSCoder) {}
    override func usingColorSpace(_ space: NSColorSpace) -> NSColor? {
        let components = value.components!
        return NSColor(srgbRed: components[0], green: components[1], blue: components[2], alpha: components[3])
    }
    override var cgColor: CGColor {
        resolutions += 1
        events?.events.append("color")
        onResolve?()
        return value
    }
}

private struct CountingShape: Shape {
    let counter: ShapeCounter
    typealias AnimatableData = EmptyAnimatableData
    var body: Never { fatalError() }
    func path(in rect: CGRect) -> Path {
        counter.calls += 1
        counter.events.append("path")
        return Path(rect.insetBy(dx: CGFloat(counter.calls), dy: 3))
    }
}

@main private struct Main {
    @MainActor static func main() {
#if MASK_PASS_CANDIDATE
        let rgb = CGColorSpaceCreateDeviceRGB()
        let colorA = CGColor(colorSpace: rgb, components: [0.25, 0.5, 0.75, 1])!
        let colorB = CGColor(colorSpace: rgb, components: [0.25, 0.5, 0.75, 1])!
        let colorAlpha = CGColor(colorSpace: rgb, components: [0.25, 0.5, 0.75, 0.5])!
        let colorGray = CGColor(colorSpace: CGColorSpaceCreateDeviceGray(), components: [0.25, 1])!
        precondition(colorA !== colorB && nativeMaskColorsEqual(colorA, colorB))
        precondition(!nativeMaskColorsEqual(colorA, colorAlpha) && !nativeMaskColorsEqual(colorA, colorGray))
#endif
        let (container, mount) = makeMask()
        let pass = NSObject()
        let images = (0..<12).map { _ in request(container, pass) }
        let pixels = bytes(images[0])
        let alphas = stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
        precondition(alphas.contains(0) && alphas.contains(255), "mask must contain ink and clear corners")
        precondition(images.allSatisfy { bytes($0) == pixels })
        let count = identities(images)
        print("MASK RASTERS", count, "requests", images.count)
        fflush(stdout)
#if MASK_PASS_CANDIDATE
        precondition(count == 1)
        let nextPass = NSObject()
        let nextImage = request(container, nextPass)
        precondition(nextImage !== images[0] && bytes(nextImage) == pixels)
        let shape = mount.controller.view as! NativeShapeView
        precondition(shape.reusableMask)
        var previous = nextImage
        func changed(_ mutation: () -> Void) {
            mutation()
            let changed = request(container, nextPass)
            precondition(changed !== previous)
            precondition(request(container, nextPass) === changed)
            previous = changed
        }
        shape.needsDisplay = true
        changed { shape.paint = .solid(.black) }
        changed { shape.fillStyle = FillStyle(antialiased: false) }
        changed { shape.frame = CGRect(x: 1, y: 0, width: 46, height: 40) }
        changed { shape.bounds = CGRect(x: 2, y: 0, width: 46, height: 40) }
        func rotation(_ name: String, read: () -> CGFloat, write: () -> Void) {
            let original = read()
            write()
            if read() == original {
                precondition(request(container, nextPass) === previous)
                print("ROTATION SETTER UNSUPPORTED", name)
            } else {
                let rotated = request(container, nextPass)
                precondition(rotated !== previous && request(container, nextPass) === rotated)
                previous = rotated
            }
        }
        rotation("frame", read: { shape.frameRotation }, write: { shape.frameRotation = 5 })
        rotation("bounds", read: { shape.boundsRotation }, write: { shape.boundsRotation = 7 })
        changed { shape.clipsToBounds.toggle() }
        changed { shape.alphaValue = 0.5 }
        changed { shape.isHidden = true }
        changed { shape.isHidden = false }
        changed { container.bounds = CGRect(x: 0, y: 0, width: 50, height: 42) }
        changed { container.maskView = shape }

        // Exhausted budgets fall back to honest repeated rendering.
        let cappedPass = NSObject()
        let budget = NativeMaskPassBudget()
        precondition(budget.reserve(32 * 1024 * 1024))
        objc_setAssociatedObject(cappedPass, &nativeMaskPassBudgetKey, budget, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        let capA = request(container, cappedPass), capB = request(container, cappedPass)
        precondition(capA !== capB && bytes(capA) == bytes(capB))
        let countBudget = NativeMaskPassBudget()
        for _ in 0..<64 { precondition(countBudget.reserve(4)) }
        precondition(!countBudget.reserve(4))

        // Native/dynamic paints and unknown shape closures do not acquire reuse.
        let dynamic = HostedControllerMount(NativeShapeContent(shape: RoundedRectangle(cornerRadius: 12), style: Color(nsColor: .labelColor), fillStyle: FillStyle()))
        let dynamicShape = dynamic.controller.view as! NativeShapeView
        precondition(!dynamicShape.reusableMask)
        dynamicShape.frame = container.bounds
        container.maskView = dynamicShape
        let dynamicA = request(container, pass), dynamicB = request(container, pass)
        precondition(dynamicA !== dynamicB)
        dynamic.dismantle()

        let counter = ShapeCounter()
        let custom = HostedControllerMount(NativeShapeContent(shape: CountingShape(counter: counter), style: Color(.sRGB, white: 1), fillStyle: FillStyle()))
        let customShape = custom.controller.view as! NativeShapeView
        precondition(!customShape.reusableMask)
        customShape.frame = container.bounds
        container.maskView = customShape
        let customA = request(container, pass), customB = request(container, pass)
        precondition(counter.calls == 2 && customA !== customB && bytes(customA) != bytes(customB))
        custom.dismantle()

        let uneven = HostedControllerMount(NativeShapeContent(shape: UnevenRoundedRectangle(topLeadingRadius: 8, bottomTrailingRadius: 12), style: Color(.sRGB, white: 1), fillStyle: FillStyle()))
        let unevenShape = uneven.controller.view as! NativeShapeView
        precondition(unevenShape.reusableMask)
        unevenShape.frame = container.bounds
        container.maskView = unevenShape
        let unevenA = request(container, pass), unevenB = request(container, pass)
        precondition(unevenA === unevenB)
        uneven.dismantle()

        let gradient = LinearGradient(colors: [Color(.sRGB, white: 1, opacity: 0), Color(.sRGB, white: 1)], startPoint: .leading, endPoint: .trailing)
        let graded = HostedControllerMount(NativeShapeContent(shape: Rectangle(), style: gradient, fillStyle: FillStyle()))
        let gradedShape = graded.controller.view as! NativeShapeView
        precondition(gradedShape.reusableMask)
        gradedShape.frame = container.bounds
        container.maskView = gradedShape
        let gradedA = request(container, pass), gradedB = request(container, pass)
        precondition(gradedA === gradedB)
        graded.dismantle()

        // Production default provenance is selected by nativePaint, not by Color(nsColor:).
        let system = HostedControllerMount(NativeShapeContent(shape: UnevenRoundedRectangle(topLeadingRadius: 8), style: ForegroundStyle(), fillStyle: FillStyle()))
        let systemShape = system.controller.view as! NativeShapeView
        precondition(systemShape.reusableMask && systemShape.paint.isSystemSolid)
        let systemContainer = NativeMaskContainer(frame: CGRect(x: 0, y: 0, width: 48, height: 40))
        systemShape.frame = systemContainer.bounds
        systemContainer.maskView = systemShape
        let systemPass = NSObject()
        let originalSystem = request(systemContainer, systemPass)
        precondition(request(systemContainer, systemPass) === originalSystem)

        // Controlled palette adapter models a known system color resolving anew in drawing context.
        let palette = PaletteColor()
        systemShape.paint = .systemSolid(palette)
        let outerContext = CGContext(data: nil, width: 99, height: 70, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let originalGraphics = NSGraphicsContext.current
        let sentinel = NSGraphicsContext(cgContext: outerContext, flipped: false)
        NSGraphicsContext.current = sentinel
        palette.onResolve = {
            precondition(NSGraphicsContext.current?.cgContext.width == 48)
            precondition(NSGraphicsContext.current?.cgContext.height == 40)
            precondition(systemContainer.maskImage() == nil, "snapshot resolution must preserve reentry guard")
        }
        let red = request(systemContainer, systemPass)
        precondition(request(systemContainer, systemPass) === red && palette.resolutions == 2)
        precondition(NSGraphicsContext.current === sentinel && systemShape.maskSolidColorOverride == nil)
        let revision = systemShape.rasterRevision
        palette.value = CGColor(red: 0, green: 0, blue: 1, alpha: 0.5)
        let blue = request(systemContainer, systemPass)
        precondition(blue !== red && bytes(blue) != bytes(red))
        precondition(systemShape.rasterRevision == revision && palette.resolutions == 3)
        precondition(request(systemContainer, systemPass) === blue && palette.resolutions == 4)
        precondition(NSGraphicsContext.current === sentinel && systemShape.maskSolidColorOverride == nil)
        NSGraphicsContext.current = originalGraphics
        systemContainer.maskView = nil
        system.dismantle()

        let ordering = ShapeCounter()
        let arbitraryColor = PaletteColor()
        arbitraryColor.events = ordering
        let ordered = HostedControllerMount(NativeShapeContent(shape: CountingShape(counter: ordering), style: Color(nsColor: arbitraryColor), fillStyle: FillStyle()))
        let orderedShape = ordered.controller.view as! NativeShapeView
        precondition(!orderedShape.reusableMask && !orderedShape.paint.isSystemSolid)
        orderedShape.frame = container.bounds
        container.maskView = orderedShape
        _ = request(container, pass)
        _ = request(container, pass)
        precondition(ordering.events == ["path", "color", "path", "color"], "custom callback frequency and order must remain unchanged")
        ordered.dismantle()
#endif
        // Arbitrary views, nested masks and reentry preserve normal drawing.
        let reentrant = ReentrantMask(frame: container.bounds)
        reentrant.container = container
        container.maskView = reentrant
        let arbitraryA = request(container, pass), arbitraryB = request(container, pass)
        precondition(arbitraryA !== arbitraryB && reentrant.calls == 2)
        let (inner, innerMount) = makeMask()
        container.maskView = inner
        let nestedA = request(container, pass), nestedB = request(container, pass)
        precondition(nestedA !== nestedB && bytes(nestedA) == bytes(nestedB))
        innerMount.dismantle()
        mount.dismantle()
        container.maskView = nil

#if MASK_PASS_CANDIDATE
        weak var releasedContainer: NativeMaskContainer?
        weak var releasedShape: NSView?
        autoreleasepool {
            let (temporary, owner) = makeMask()
            releasedContainer = temporary
            releasedShape = owner.controller.view
            _ = request(temporary, pass)
            owner.dismantle()
            temporary.maskView = nil
        }
        precondition(releasedContainer == nil && releasedShape == nil, "pass budget cannot retain views")
        precondition(count == 1)
#else
        precondition(count == 12)
#endif
        print("MASK REUSE PASS")
    }
}
