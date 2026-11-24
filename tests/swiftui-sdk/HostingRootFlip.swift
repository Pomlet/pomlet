import AppKit
import SwiftUI

@MainActor final class MarkerView: NSView {
    static var live: [MarkerView] = []
    var rowID = 0
    override var intrinsicContentSize: NSSize { NSSize(width: 80, height: 20) }
    override func draw(_ dirtyRect: NSRect) {
        fputs("MARKER row=\(rowID) CTM=\(String(describing: NSGraphicsContext.current?.cgContext.ctm)) contextFlipped=\(NSGraphicsContext.current?.isFlipped ?? false)\n", stderr)
        (rowID == 0 ? NSColor.red : NSColor.blue).setFill()
        bounds.fill()
    }
}

struct Marker: NSViewRepresentable {
    let rowID: Int
    func makeNSView(context: Context) -> MarkerView {
        let view = MarkerView(frame: .zero)
        MarkerView.live.append(view)
        return view
    }
    func updateNSView(_ view: MarkerView, context: Context) { view.rowID = rowID }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarkerView, context: Context) -> CGSize? {
        CGSize(width: 80, height: 20)
    }
}

@main struct Run {
    @MainActor static func main() {
        _ = NSApplication.shared
        let host = NSHostingController(rootView: VStack(spacing: 4) {
            Marker(rowID: 0)
            Marker(rowID: 1)
        }.frame(width: 100, height: 100))
        host.view.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        host.view.layoutSubtreeIfNeeded()
        let markers = MarkerView.live.sorted { $0.rowID < $1.rowID }
        precondition(markers.count == 2)
        let rects = markers.map { $0.convert($0.bounds, to: host.view) }
        fputs("HOST flipped=\(host.view.isFlipped) rows=\(rects)\n", stderr)
        precondition(host.view.isFlipped)
        precondition(rects[0].minY < rects[1].minY)
        precondition(abs(Double(rects[1].minY - rects[0].minY) - 24) < 0.01)

        var control = [UInt8](repeating: 0, count: 100 * 100 * 4)
        control.withUnsafeMutableBytes { storage in
            let cg = CGContext(data: storage.baseAddress, width: 100, height: 100,
                               bitsPerComponent: 8, bytesPerRow: 400,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            cg.setFillColor(NSColor.red.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: 100, height: 10))
            cg.setFillColor(NSColor.blue.cgColor)
            cg.fill(CGRect(x: 0, y: 90, width: 100, height: 10))
        }
        fputs("RAW BITMAP y0=\(Array(control[0..<4])) y99=\(Array(control[39600..<39604]))\n", stderr)

        var pixels = [UInt8](repeating: 0, count: 100 * 100 * 4)
        pixels.withUnsafeMutableBytes { storage in
            let cg = CGContext(data: storage.baseAddress, width: 100, height: 100,
                               bitsPerComponent: 8, bytesPerRow: 400,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            host.view.displayIgnoringOpacity(host.view.bounds, in: NSGraphicsContext(cgContext: cg, flipped: false))
        }
        func pixel(_ rect: NSRect) -> [UInt8] {
            let x = Int(rect.midX)
            let y = Int(rect.midY)
            let offset = (y * 100 + x) * 4
            return Array(pixels[offset..<offset + 4])
        }
        let red = pixel(rects[0]), blue = pixel(rects[1])
        fputs("PIXELS top=\(red) bottom=\(blue)\n", stderr)
        precondition(red[0] > 240 && red[1] < 15 && red[2] < 15 && red[3] == 255)
        precondition(blue[0] < 15 && blue[1] < 15 && blue[2] > 240 && blue[3] == 255)
        MarkerView.live = []
        fputs("HOSTING ROOT FLIP/ORDER/BITMAP PASS\n", stderr)
    }
}
