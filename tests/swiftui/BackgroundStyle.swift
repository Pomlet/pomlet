@testable import SwiftUI
import AppKit

private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    weak var view: NSView?
}

@MainActor private final class Foreground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.blue.setFill()
        NSBezierPath(rect: CGRect(x: 40, y: 40, width: 20, height: 20)).fill()
    }
}

private struct Child: NSViewControllerRepresentable {
    let counts: Counts

    func makeCoordinator() -> Counts { counts }

    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = Foreground(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        counts.view = controller.view
        return controller
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: 37, height: 19)
    }

    func updateNSViewController(_ controller: NSViewController, context: Context) { counts.updated += 1 }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Counts) { coordinator.dismantled += 1 }
}

@MainActor private func pixels(_ view: NSView) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: 100 * 100 * 4)
    bytes.withUnsafeMutableBytes { data in
        let context = CGContext(data: data.baseAddress, width: 100, height: 100, bitsPerComponent: 8,
                                bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
    }
    return bytes
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counts = Counts()
        var host = Optional(NSHostingController(rootView: Child(counts: counts).background(Color.red)))
        host!.view.setFrameSize(CGSize(width: 100, height: 100))
        let layers = host!.children[0] as! NativeLayersController
        let foreground = counts.view!
        let background = layers.view.subviews[0]
        precondition(layers.view.subviews.count == 2 && layers.view.subviews[1] === foreground)
        precondition(background.frame == layers.view.bounds && foreground.frame == layers.view.bounds)
        let measured = layers.measurePrimary(ProposedViewSize(width: 100, height: 100))!
        precondition(measured.width == 37 && measured.height == 19)

        let first = pixels(layers.view)
        precondition(first[50 * 400 + 50 * 4 + 2] == 255 && first[50 * 400 + 50 * 4] == 0)
        precondition(first[50 * 400 + 4] == 255 && first[50 * 400 + 7] == 255)
        host!.rootView = Child(counts: counts).background(Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1), ignoresSafeAreaEdges: [.leading])
        precondition(counts.made == 1 && counts.updated == 2 && counts.view === foreground)
        precondition(layers.view.subviews[0] === background)
        let second = pixels(layers.view)
        precondition(second[50 * 400 + 5] == 255 && second[50 * 400 + 4] == 0)
        precondition(second[50 * 400 + 50 * 4 + 2] == 255)

        layers.update(primary: Child(counts: counts), secondary: Rectangle().fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)), isOverlay: false, alignment: .center)
        let gradient = pixels(layers.view)
        precondition(gradient[50 * 400 + 5 * 4] > gradient[50 * 400 + 95 * 4])
        precondition(gradient[50 * 400 + 5 * 4 + 2] < gradient[50 * 400 + 95 * 4 + 2])
        layers.update(primary: Child(counts: counts), secondary: Rectangle().fill(ForegroundStyle()).foregroundStyle(Color.red), isOverlay: false, alignment: .center)
        let environment = pixels(layers.view)
        precondition(environment[50 * 400 + 4] == 255 && environment[50 * 400 + 7] == 255)

        layers.removeLayers()
        host = nil
        precondition(counts.dismantled == 1 && foreground.superview == nil)
        print("BACKGROUND STYLE OWNED PIXELS LIFECYCLE PASS")
        fflush(nil)
    }
}
