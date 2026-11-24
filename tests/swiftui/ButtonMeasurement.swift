@testable import SwiftUI
import AppKit

@MainActor private func checkSize(_ actual: CGSize?, _ width: CGFloat, _ height: CGFloat, _ label: String) {
    guard let actual else { fatalError("\(label): missing measurement") }
    precondition(abs(Double(actual.width - width)) < 0.001, "\(label): width \(actual.width) != \(width)")
    precondition(abs(Double(actual.height - height)) < 0.001, "\(label): height \(actual.height) != \(height)")
}

@MainActor private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    var coordinatorReleased = 0
    var coordinatorID: ObjectIdentifier?
}

@MainActor private final class LabelCoordinator {
    let counts: Counts
    init(_ counts: Counts) { self.counts = counts }
    deinit { MainActor.assumeIsolated { counts.coordinatorReleased += 1 } }
}

private struct MeasuredLabel: NSViewRepresentable {
    let size: CGSize
    let counts: Counts

    func makeCoordinator() -> LabelCoordinator { LabelCoordinator(counts) }

    func makeNSView(context: Context) -> NSView {
        counts.made += 1
        counts.coordinatorID = ObjectIdentifier(context.coordinator)
        return NSView(frame: CGRect(origin: .zero, size: size))
    }

    func updateNSView(_ view: NSView, context: Context) {
        precondition(counts.coordinatorID == ObjectIdentifier(context.coordinator))
        counts.updated += 1
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? { size }

    static func dismantleNSView(_ view: NSView, coordinator: LabelCoordinator) {
        coordinator.counts.dismantled += 1
    }
}

private struct RoleButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        precondition(configuration.role == .destructive)
        return NativePrimitiveButtonContent(action: configuration.trigger,
                                            label: configuration.label.frame(width: 46, height: 24), isBordered: false)
    }
}

@main private struct ButtonMeasureOwned {
    @MainActor static func main() {
        _ = NSApplication.shared
        let fixed = Color.red.frame(width: 40, height: 18)
        let plain = NativePrimitiveButtonContent(action: {}, label: fixed, isBordered: false)
        let plainContext = type(of: plain).Context(coordinator: ())
        let plainController = plain.makeNSViewController(context: plainContext)
        _ = plainController.view
        checkSize(plain.sizeThatFits(ProposedViewSize(width: nil, height: nil), nsViewController: plainController, context: plainContext), 40, 18, "plain ideal")
        checkSize(plain.sizeThatFits(ProposedViewSize(width: 0, height: 0), nsViewController: plainController, context: plainContext), 40, 18, "plain zero")

        let bordered = NativePrimitiveButtonContent(action: {}, label: fixed, isBordered: true)
        let context = type(of: bordered).Context(coordinator: ())
        let controller = bordered.makeNSViewController(context: context)
        _ = controller.view
        checkSize(bordered.sizeThatFits(ProposedViewSize(width: nil, height: nil), nsViewController: controller, context: context), 64, 26, "bordered ideal")
        checkSize(bordered.sizeThatFits(ProposedViewSize(width: 0, height: 0), nsViewController: controller, context: context), 50, 26, "bordered zero")
        checkSize(bordered.sizeThatFits(ProposedViewSize(width: 60, height: 60), nsViewController: controller, context: context), 60, 26, "bordered compressed")
        controller.view.frame.size = CGSize(width: 100, height: 52)
        let labelFrame = controller.view.subviews[0].frame
        checkSize(labelFrame.size, 40, 18, "centered label")
        precondition(labelFrame.origin == CGPoint(x: 30, y: 17))
        precondition(controller.view.hitTest(CGPoint(x: 50, y: 26)) === controller.view)

        plain.updateNSViewController(controller, context: context)
        checkSize(plain.sizeThatFits(ProposedViewSize(width: nil, height: nil), nsViewController: controller, context: context), 40, 18, "updated border")
        precondition(!(controller.view as! NSButton).isBordered)

        let wrapped = Button(action: {}) { fixed }.buttonStyle(PlainButtonStyle())
        let host = NSHostingController(rootView: wrapped)
        checkSize(host.measureRoot(ProposedViewSize(width: nil, height: nil)), 40, 18, "transparent style and button")

        let text = Text("TRACE").font(.system(size: 14))
        let textHost = NSHostingController(rootView: text)
        let textSize = textHost.measureRoot(ProposedViewSize(width: nil, height: nil))!
        let textButton = NSHostingController(rootView: Button(action: {}) { text })
        checkSize(textButton.measureRoot(ProposedViewSize(width: nil, height: nil)), textSize.width + 24, textSize.height + 8, "text native insets")

        var styledPresses = 0
        let roleHost = NSHostingController(rootView: Button(role: .destructive, action: { styledPresses += 1 }) {
            fixed
        }.buttonStyle(RoleButtonStyle()))
        checkSize(roleHost.measureRoot(ProposedViewSize(width: nil, height: nil)), 46, 24, "custom style measurement and role")
        func findButton(_ view: NSView) -> NSButton? {
            if let button = view as? NSButton { return button }
            for child in view.subviews {
                if let button = findButton(child) { return button }
            }
            return nil
        }
        findButton(roleHost.view)!.performClick(nil)
        precondition(styledPresses == 1)

        plainController.view.frame.size = CGSize(width: 100, height: 52)
        let image = CGContext(data: nil, width: 100, height: 52, bitsPerComponent: 8, bytesPerRow: 400,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        image.setFillColor(CGColor(gray: 1, alpha: 1))
        image.fill(CGRect(x: 0, y: 0, width: 100, height: 52))
        plainController.view.displayIgnoringOpacity(plainController.view.bounds, in: NSGraphicsContext(cgContext: image, flipped: false))
        let bytes = image.data!.assumingMemoryBound(to: UInt8.self)
        var redPixels = 0
        for y in 0..<52 {
            for x in 0..<100 {
                let offset = (y * 100 + x) * 4
                if bytes[offset] > 250 && bytes[offset + 1] < 5 && bytes[offset + 2] < 5 {
                    precondition((30..<70).contains(x) && (17..<35).contains(y), "label paint outside centered natural bounds")
                    redPixels += 1
                }
            }
        }
        precondition(redPixels == 720, "centered natural label must paint all 40x18 pixels")

        let counts = Counts()
        weak var weakController: NSViewController?
        var presses = 0
        do {
            let initial = NativePrimitiveButtonContent(action: { presses += 1 }, label: MeasuredLabel(size: CGSize(width: 40, height: 18), counts: counts), isBordered: true)
            let context = type(of: initial).Context(coordinator: ())
            let controller = initial.makeNSViewController(context: context)
            weakController = controller
            let button = controller.view as! NSButton
            button.performClick(nil)
            precondition(presses == 1)
            let replacement = NativePrimitiveButtonContent(action: { presses += 10 }, label: MeasuredLabel(size: CGSize(width: 70, height: 22), counts: counts), isBordered: false)
            replacement.updateNSViewController(controller, context: context)
            checkSize(replacement.sizeThatFits(ProposedViewSize(width: nil, height: nil), nsViewController: controller, context: context), 70, 22, "reused label measurement")
            button.frame.size = CGSize(width: 120, height: 60)
            precondition(button.subviews[0].frame == CGRect(x: 25, y: 19, width: 70, height: 22))
            button.performClick(nil)
            precondition(presses == 11)
            precondition(counts.made == 1 && counts.updated >= 2 && counts.dismantled == 0)
        }
        precondition(weakController == nil)
        precondition(counts.dismantled == 1 && counts.coordinatorReleased == 1)
        print("BUTTON MEASURE OWNED PASS")
    }
}
