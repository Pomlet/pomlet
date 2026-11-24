import AppKit

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let w = 120, h = 60
        let text = NSAttributedString(string: "fixture", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black])
        func bytes(_ context: CGContext) -> [UInt8] {
            Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: w*h*4))
        }
        func run(_ depth: Int, _ alpha: CGFloat = 1, _ sequential: Bool = false) -> ([UInt8],[UInt8]) {
            let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            defer { NSGraphicsContext.current = previous }
            context.setAlpha(alpha)
            for _ in 0..<depth { context.beginTransparencyLayer(auxiliaryInfo: nil) }
            if depth > 0 && !sequential {
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: w, height: h))
            }
            if sequential {
                let marker = NSAttributedString(string: "I", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black])
                marker.draw(at: CGPoint(x: 20, y: 20))
                for _ in 0..<depth { context.endTransparencyLayer() }
                for _ in 0..<depth { context.beginTransparencyLayer(auxiliaryInfo: nil) }
                marker.draw(at: CGPoint(x: 60, y: 20))
            } else { text.draw(at: CGPoint(x: 20, y: 20)) }
            let before = bytes(context)
            for _ in 0..<depth { context.endTransparencyLayer() }
            return (before, bytes(context))
        }
        let direct = run(0).1
        precondition(direct.contains { $0 < 100 })
        for depth in [1, 2] {
            let (before, after) = run(depth)
            precondition(before.allSatisfy { $0 == 255 }, "uncomposited glyphs must not leak to parent")
            let difference = zip(direct, after).map { abs(Int($0)-Int($1)) }.max()!
            fputs("TEXT LAYER depth \(depth) maxDifference \(difference)\n", stderr)
            precondition(difference <= 1, "completed opaque groups preserve glyph ink")
            let half = run(depth, 0.5).1
            let differences = zip(direct, half).map { abs(Int($1)-((Int($0)+255)/2)) }
            fputs("TEXT LAYER alpha depth \(depth) maxDifference \(differences.max()!)\n", stderr)
            precondition(differences.max()! <= 2, "outer group alpha is applied once")
        }
        let sequentialDirect = run(0, 1, true).1
        let sequentialGrouped = run(1, 1, true).1
        precondition(zip(sequentialDirect, sequentialGrouped).allSatisfy { abs(Int($0)-Int($1)) <= 1 })
        fputs("TEXT LAYER PASS\n", stderr)
    }
}
