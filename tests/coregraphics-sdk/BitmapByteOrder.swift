import CoreGraphics
import Foundation

@main
struct BitmapByteOrderProbe {
    static func main() {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let formats: [(String, CGBitmapInfo, [UInt8])] = [
            ("default", [], [255, 128, 64, 255]),
            ("little", .byteOrder32Little, [255, 64, 128, 255]),
            ("big", .byteOrder32Big, [255, 128, 64, 255]),
        ]

        func context(_ order: CGBitmapInfo) -> CGContext {
            CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                      bytesPerRow: 4, space: colorSpace,
                      bitmapInfo: order.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
        }

        func bytes(_ context: CGContext) -> [UInt8] {
            Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: 4))
        }

        func check(_ actual: [UInt8], _ expected: [UInt8], _ label: String) {
            print("\(label): \(actual)")
            fflush(stdout)
            precondition(zip(actual, expected).allSatisfy { abs(Int($0.0) - Int($0.1)) <= 1 }, label)
        }

        for (name, order, expected) in formats {
            let bitmap = context(order)
            bitmap.setBlendMode(.copy)
            bitmap.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 0.5, 0.25, 1])!)
            bitmap.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            check(bytes(bitmap), expected, "\(name) opaque fill")

            let image = bitmap.makeImage()!
            let decoded = context([])
            decoded.setBlendMode(.copy)
            decoded.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            check(bytes(decoded), formats[0].2, "\(name) image read")

            bitmap.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 0.5, 0.25, 0.5])!)
            bitmap.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            let translucent: [UInt8] = name == "little" ? [128, 32, 64, 128] : [128, 64, 32, 128]
            check(bytes(bitmap), translucent, "\(name) translucent fill")
        }

        print("RGB alpha-last default, little and big byte order: PASS")
    }
}
