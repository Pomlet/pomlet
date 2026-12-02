import AppKit

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let font = NSFont.userFixedPitchFont(ofSize: 20)!
        let storage = NSTextStorage()
        storage.setAttributedString(NSAttributedString(string: "F", attributes: [.font: font]))
        let manager = NSLayoutManager()
        let container = NSTextContainer(containerSize: CGSize(width: 100, height: 100))
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        _ = manager.glyphRange(for: container)
        let glyph = withExtendedLifetime(storage) { pomletFirstLayoutGlyph(manager) }
        precondition(glyph != 0)
        let cgFont = CGFont(font.fontName as CFString)!
        let w = 100, h = 100
        func image(_ yScale: CGFloat, _ ctmFlipped: Bool) -> [UInt8] {
            let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFont(cgFont)
            c.setFontSize(20)
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            if ctmFlipped {
                c.translateBy(x: 0, y: 100)
                c.scaleBy(x: 1, y: -1)
            }
            c.textMatrix = CGAffineTransform(scaleX: 1, y: yScale)
            c.textPosition = CGPoint(x: 40, y: 50)
            pomletLogGlyphMatrix(c)
            pomletShowGlyphsWithAdvances(c, [glyph], [.zero], 1)
            return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: w*h*4))
        }
        for ctm in [false, true] {
            for scale in [CGFloat(1), 1.5] {
                let normal = image(scale, ctm)
                let reflected = image(-scale, ctm)
                var difference = 0
                for y in 0..<h {
                    for x in 0..<w*4 {
                        difference = max(difference, abs(Int(normal[y*w*4+x])-Int(reflected[(h-1-y)*w*4+x])))
                    }
                }
                fputs("GLYPH REFLECTION ctmFlip \(ctm) scale \(scale) mirrorDifference \(difference)\n", stderr)
                precondition(normal.contains { $0 != 0 } && reflected.contains { $0 != 0 })
                func rowBounds(_ pixels: [UInt8]) -> (Int,Int) {
                    let rows = (0..<h).filter { y in (0..<w).contains { pixels[(y*w+$0)*4+3] > 0 } }
                    return (rows.first!, rows.last!)
                }
                var maskDifference = 0
                for y in 0..<h {
                    for x in 0..<w {
                        if (normal[(y*w+x)*4+3] >= 128) != (reflected[((h-1-y)*w+x)*4+3] >= 128) {
                            maskDifference += 1
                        }
                    }
                }
                let normalBounds = rowBounds(normal)
                let reflectedBounds = rowBounds(reflected)
                fputs("REFLECT BOUNDS normal \(normalBounds) reflected \(reflectedBounds) maskDifference \(maskDifference)\n", stderr)
                precondition(abs(normalBounds.0 + reflectedBounds.1 - (h-1)) <= 1)
                precondition(abs(normalBounds.1 + reflectedBounds.0 - (h-1)) <= 1)
                // Native antialiasing changes three thresholded edge pixels on this
                // asymmetric glyph. The mirrored ink shape must still agree.
                precondition(maskDifference <= 5, "glyph ink reflects about its baseline")
            }
        }
        fputs("GLYPH REFLECTION PASS\n", stderr)
    }
}
