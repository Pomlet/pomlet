import Foundation
import CoreGraphics

@main struct Main {
    static func main() {
        let space = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil, width: 4, height: 1, bitsPerComponent: 8, bytesPerRow: 16,
                                space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        context.setFillColor(CGColor(colorSpace: space, components: [0, 0, 0, 1])!)
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 1))
        for (x, color) in [
            (0, CGColor(colorSpace: space, components: [1, 0, 0, 1])!),
            (1, CGColor(colorSpace: space, components: [0, 1, 0, 1])!),
            (2, CGColor(colorSpace: space, components: [0, 0, 1, 1])!),
            (3, CGColor(colorSpace: space, components: [1, 0, 0, 0.5])!)
        ] {
            context.setFillColor(color)
            context.fill(CGRect(x: x, y: 0, width: 1, height: 1))
        }
        precondition(context.alphaInfo == .noneSkipFirst)
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        precondition(Array(UnsafeBufferPointer(start: bytes, count: 3)) == [0, 0, 255], "little-endian red mapping")
        precondition(Array(UnsafeBufferPointer(start: bytes + 4, count: 3)) == [0, 255, 0], "green mapping")
        precondition(Array(UnsafeBufferPointer(start: bytes + 8, count: 3)) == [255, 0, 0], "blue mapping")
        precondition(bytes[12] == 0 && bytes[13] == 0 && (127...128).contains(bytes[14]), "half-alpha red blends against opaque black")

        let image = context.makeImage()!
        context.setFillColor(CGColor(colorSpace: space, components: [0, 0, 0, 1])!)
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 1))
        let output = CGContext(data: nil, width: 4, height: 1, bitsPerComponent: 8, bytesPerRow: 16,
                               space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        output.draw(image, in: CGRect(x: 0, y: 0, width: 4, height: 1))
        let rgba = output.data!.assumingMemoryBound(to: UInt8.self)
        precondition(rgba[0] == 255 && rgba[1] == 0 && rgba[2] == 0 && rgba[3] == 255, "image red and opaque alpha")
        precondition(rgba[4] == 0 && rgba[5] == 255 && rgba[6] == 0 && rgba[7] == 255)
        precondition(rgba[8] == 0 && rgba[9] == 0 && rgba[10] == 255 && rgba[11] == 255)
        precondition((127...128).contains(rgba[12]) && rgba[13] == 0 && rgba[14] == 0 && rgba[15] == 255,
                     "snapshot retains blended opaque pixel after source redraw")
        fputs("OPAQUE BGRX SDK CHANNELS, SOURCE-OVER, ALPHA255 AND SNAPSHOT LIFETIME PASS\n", stderr)
    }
}
