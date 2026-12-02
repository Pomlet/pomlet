import AppKit

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let font = NSFont.userFixedPitchFont(ofSize: 20)!
        let cgFont = CGFont(font.fontName as CFString)!
        let storage = NSTextStorage()
        storage.setAttributedString(NSAttributedString(string: "I", attributes: [.font: font]))
        let manager = NSLayoutManager()
        let container = NSTextContainer(containerSize: NSSize(width: 100, height: 100))
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        _ = manager.glyphRange(for: container)
        let glyph = withExtendedLifetime(storage) { pomletFirstLayoutGlyph(manager) }
        precondition(glyph != 0)
        func image(_ matrix: CGAffineTransform, _ advance: CGSize, _ sequential: Bool, _ ctm: CGAffineTransform) -> [UInt8] {
            let w = 180, h = 180
            var result = [UInt8](repeating: 0, count: w*h*4)
            result.withUnsafeMutableBytes { bytes in
                let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.concatenate(ctm)
                context.setFont(cgFont)
                context.setFontSize(20)
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.textMatrix = matrix
                context.textPosition = CGPoint(x: 70, y: 70)
                if sequential {
                    pomletShowGlyphsWithAdvances(context, [glyph, glyph], [advance, .zero], 2)
                } else {
                    pomletShowGlyphsWithAdvances(context, [glyph], [.zero], 1)
                    let offset = CGPoint(x: advance.width, y: advance.height)
                    context.textPosition = CGPoint(x: 70+offset.x, y: 70+offset.y)
                    pomletShowGlyphsWithAdvances(context, [glyph], [.zero], 1)
                }
            }
            return result
        }
        let cases: [(String, CGAffineTransform, CGSize, CGAffineTransform)] = [
            ("horizontal", .identity, CGSize(width: 24, height: 0), .identity),
            ("vertical", .identity, CGSize(width: 0, height: 30), .identity),
            ("scaled", CGAffineTransform(scaleX: 1.5, y: 2), CGSize(width: 24, height: 4), .identity),
            ("rotated", CGAffineTransform(rotationAngle: .pi/2), CGSize(width: 24, height: 0), .identity),
            ("CTM scaled", .identity, CGSize(width: 24, height: 4), CGAffineTransform(scaleX: 1.2, y: 1.2)),
            ("CTM rotated", .identity, CGSize(width: 24, height: 0), CGAffineTransform(rotationAngle: -.pi/6))
        ]
        for (name, matrix, advance, ctm) in cases {
            let actual = image(matrix, advance, true, ctm)
            let expected = image(matrix, advance, false, ctm)
            precondition(actual.contains(where: { $0 != 0 }))
            let changed = zip(actual, expected).filter { $0 != $1 }.count
            fputs("GLYPH ADVANCE \(name) differing bytes \(changed)\n", stderr)
            precondition(changed == 0)
        }
        fputs("GLYPH ADVANCES PASS\n", stderr)
    }
}
