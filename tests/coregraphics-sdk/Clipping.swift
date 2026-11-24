import CoreGraphics

@main
private struct ClippingProbe {
    private static let bounds = CGRect(x: 0, y: 0, width: 64, height: 64)

    private static func context() -> CGContext {
        CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
                  bytesPerRow: 256, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                      | CGBitmapInfo.byteOrder32Big.rawValue)!
    }

    private static func alpha(_ context: CGContext, _ x: Int, _ y: Int) -> UInt8 {
        context.data!.assumingMemoryBound(to: UInt8.self)[y * 256 + x * 4 + 3]
    }

    private static func fill(_ context: CGContext) {
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(bounds)
    }

    static func main() {
        let ellipse = context()
        ellipse.saveGState()
        ellipse.addEllipse(in: bounds)
        ellipse.clip()
        fill(ellipse)
        precondition(alpha(ellipse, 0, 0) == 0)
        precondition(alpha(ellipse, 32, 32) == 255)

        ellipse.restoreGState()
        fill(ellipse)
        precondition(alpha(ellipse, 0, 0) == 255)

        let intersection = context()
        intersection.addEllipse(in: bounds)
        intersection.clip()
        intersection.addEllipse(in: CGRect(x: 16, y: 0, width: 64, height: 64))
        intersection.clip()
        fill(intersection)
        precondition(alpha(intersection, 8, 32) == 0)
        precondition(alpha(intersection, 40, 32) == 255)
        precondition(alpha(intersection, 63, 0) == 0)

        for evenOdd in [false, true] {
            let ring = context()
            ring.addRect(bounds)
            ring.addRect(CGRect(x: 16, y: 16, width: 32, height: 32))
            ring.clip(using: evenOdd ? .evenOdd : .winding)
            fill(ring)
            precondition(alpha(ring, 8, 8) == 255)
            precondition(alpha(ring, 32, 32) == (evenOdd ? 0 : 255))
        }

        print("Curved clipping, intersection, graphics-state restoration and fill rules: PASS")
    }
}
