@testable import SwiftUI
import AppKit
#if POMLET_NATIVE
#endif

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let content = VStack(spacing: 0, content: { TupleView((
            Color.red.frame(width: 100, height: 300),
            Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1).frame(width: 100, height: 300),
            Color.blue.frame(width: 100, height: 300)
        )) }).background(Color.white)
#if POMLET_NATIVE
        let view = NSHostingView(rootView: ScrollView(.vertical, showsIndicators: false) { content }.frame(width: 120, height: 80))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 80), styleMask: [], backing: .buffered, defer: false)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
#else
        let host = NSHostingController(rootView: ScrollView(.vertical, showsIndicators: false) { content })
        let view = host.view
        view.frame = CGRect(x: 0, y: 0, width: 120, height: 80)
#endif
        func find(_ parent: NSView) -> NSScrollView? {
            if let scroll = parent as? NSScrollView { return scroll }
            return parent.subviews.lazy.compactMap(find).first
        }
        let scroll = find(view)!
        let document = scroll.documentView!
#if POMLET_NATIVE
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let color = bitmap.colorAt(x: bitmap.pixelsWide/2, y: bitmap.pixelsHigh/2)!.usingColorSpace(.deviceRGB)!
        let red = color.redComponent, green = color.greenComponent, blue = color.blueComponent
#else
        func pixels() -> (CGFloat, CGFloat, CGFloat) {
            let context = CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 8, bytesPerRow: 120*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
            view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
            let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
            let offset = (40*120+60)*4
            return (CGFloat(bytes[offset])/255, CGFloat(bytes[offset+1])/255, CGFloat(bytes[offset+2])/255)
        }
        let (red, green, blue) = pixels()
#endif
        let dominant = red > green && red > blue ? "red" : blue > red && blue > green ? "blue" : "other"
        fputs("SCROLL TOP docClass=\(type(of: document)) docFrame=\(document.frame) flipped=\(document.isFlipped) clip=\(scroll.contentView.bounds) dominant=\(dominant) rgb=\(red),\(green),\(blue)\n", stderr)
#if POMLET_NATIVE
        precondition(dominant == "red", "native SwiftUI initially shows first/top stripe")
#else
        precondition(dominant == "red" && document.isFlipped, "SwiftUI scroll initially shows top stripe")
        document.scroll(CGPoint(x: 0, y: 820))
        let after = pixels()
        precondition(after.2 > after.0 && after.2 > after.1 && scroll.contentView.bounds.origin.y == 820, "after scrolling, bottom stripe is reachable in top-oriented coordinates")
        host.rootView = ScrollView(.vertical, showsIndicators: false) { content }
        precondition(scroll.documentView === document && scroll.contentView.bounds.origin.y == 820, "same content update retains document and offset")
        fputs("SCROLL INITIAL TOP RED, AFTER SCROLL BLUE, DOCUMENT IDENTITY AND OFFSET PASS\n", stderr)
#endif
    }
}
