import AppKit

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let text = NSAttributedString(string: "empty viewport", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black])
        for depth in [1, 2] {
            let context = CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.saveGState()
            context.clip(to: .zero)
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            for _ in 0..<depth { context.beginTransparencyLayer(auxiliaryInfo: nil) }
            context.clip(to: .zero)
            text.draw(at: .zero)
            for _ in 0..<depth { context.endTransparencyLayer() }
            let bytes = UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: 20*20*4)
            precondition(bytes.allSatisfy { $0 == 0 })
            context.restoreGState()
            text.draw(at: .zero)
            precondition(bytes.contains { $0 != 0 }, "valid drawing resumes after balanced empty groups")
            NSGraphicsContext.current = previous
        }
        // Darwin rejects zero-sized bitmaps; Darling's internal window surface can
        // temporarily have zero dimensions. Exercise that path when available.
        for (width, height) in [(0, 0), (0, 20), (20, 0)] {
            if let zero = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                let previous = NSGraphicsContext.current
                NSGraphicsContext.current = NSGraphicsContext(cgContext: zero, flipped: false)
                for _ in 0..<2 { zero.beginTransparencyLayer(auxiliaryInfo: nil) }
                text.draw(at: .zero)
                for _ in 0..<2 { zero.endTransparencyLayer() }
                NSGraphicsContext.current = previous
                fputs("EMPTY INTERNAL SURFACE PASS\n", stderr)
            } else { fputs("ZERO BITMAP REJECTED\n", stderr) }
        }
        fputs("EMPTY GLYPH PASS\n", stderr)
    }
}
