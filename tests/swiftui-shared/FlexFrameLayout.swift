#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
import AppKit

private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    var proposals: [CGSize] = []
    weak var child: NSView?
}
@MainActor private final class Marker: NSView {
    override func draw(_ dirtyRect: NSRect) { NSColor.red.setFill(); NSBezierPath(rect: bounds).fill() }
}
private struct Child: NSViewControllerRepresentable {
    let counts: Counts
    let size: CGSize
    func makeCoordinator() -> Counts { counts }
    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = Marker(frame: CGRect(origin: .zero, size: size))
        counts.child = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) { counts.updated += 1 }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        counts.proposals.append(CGSize(width: proposal.width ?? -1, height: proposal.height ?? -1))
        return size
    }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Counts) { coordinator.dismantled += 1 }
}
@MainActor private func flush(_ host: NSViewController) {
    host.view.layoutSubtreeIfNeeded()
}
@MainActor private func frame(_ child: NSView, in root: NSView) -> CGRect {
    var result = child.convert(child.bounds, to: root)
    if !root.isFlipped { result.origin.y = root.bounds.maxY - result.maxY }
    return result
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counts = Counts()
        autoreleasepool {
            func content(_ minimum: CGFloat?, _ ideal: CGFloat?, _ maximum: CGFloat?, _ alignment: Alignment, _ size: CGSize = CGSize(width: 120,height: 80)) -> some View {
                Child(counts: counts,size: size).frame(minWidth: minimum,idealWidth: ideal,maxWidth: maximum,minHeight: 20,maxHeight: 40,alignment: alignment).frame(width: 200,height: 100)
            }
            var host = Optional(NSHostingController(rootView: content(40,nil,60,.topLeading)))
            let root = host!.view
            root.frame = CGRect(x: 0,y: 0,width: 640,height: 480)
            flush(host!)
            let child = counts.child!
            precondition(frame(child,in:root) == CGRect(x:290,y:220,width:120,height:80), "range overflow topLeading")
            precondition(counts.proposals.contains(CGSize(width:60,height:40)))
            host!.rootView = content(40,nil,60,.bottomTrailing)
            flush(host!)
            precondition(frame(child,in:root) == CGRect(x:230,y:180,width:120,height:80), "range overflow bottomTrailing")
            host!.rootView = content(nil,nil,CGFloat.infinity,.topLeading)
            flush(host!)
            precondition(frame(child,in:root) == CGRect(x:220,y:220,width:120,height:80), "infinite maximum accepts finite proposal")
            host!.rootView = content(40,nil,nil,.topLeading)
            flush(host!)
            precondition(frame(child,in:root) == CGRect(x:260,y:220,width:120,height:80), "minimum alone follows measured child")
            host!.rootView = content(40,nil,60,.topLeading,CGSize(width:90,height:50))
            flush(host!)
            precondition(frame(child,in:root) == CGRect(x:290,y:220,width:90,height:50), "latest child size")
            host!.rootView = content(40,nil,60,.topLeading)
            root.setFrameSize(CGSize(width:300,height:200))
            flush(host!)
            precondition(frame(child,in:root) == CGRect(x:120,y:80,width:120,height:80), "retained resize")
            precondition(counts.child === child && counts.made == 1 && counts.dismantled == 0)
            var bytes = [UInt8](repeating: 0, count: 300 * 200 * 4)
            bytes.withUnsafeMutableBytes { storage in
                let context = CGContext(data: storage.baseAddress, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 1200, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                root.displayIgnoringOpacity(root.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
            }
            let painted = stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 0 }.count
            precondition(painted == 120 * 80, "unclipped child pixels \(painted)")
            host = nil
        }
        precondition(counts.dismantled == 1, "one teardown")
        fputs("FLEX FRAME GEOMETRY PROPOSALS OVERFLOW PIXELS IDENTITY ARC PASS\n", stderr)
    }
}
