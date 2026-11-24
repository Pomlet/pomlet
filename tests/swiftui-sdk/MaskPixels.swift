import AppKit
import SwiftUI

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let controller = NSHostingController(rootView:
            HStack(spacing: 0) {
                Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
                Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
            }.frame(width: 48, height: 40)
                .mask(RoundedRectangle(cornerRadius: 12, style: .circular)
                    .fill(Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1))))
        controller.view.frame = CGRect(x: 0, y: 0, width: 48, height: 40)
        controller.view.layoutSubtreeIfNeeded()
        let cg = CGContext(data: nil, width: 48, height: 40, bitsPerComponent: 8,
                           bytesPerRow: 48 * 4, space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.clear(CGRect(x: 0, y: 0, width: 48, height: 40))
        controller.view.displayIgnoringOpacity(controller.view.bounds,
                                               in: NSGraphicsContext(cgContext: cg, flipped: false))
        let pixels = cg.data!.assumingMemoryBound(to: UInt8.self)
        let center = (20 * 48 + 24) * 4
        precondition(pixels[3] == 0, "rounded mask must clear the corner")
        precondition(pixels[center + 3] > 240, "content must remain visible")
        var filled = 0, clear = 0
        for pixel in 0..<(48 * 40) {
            if pixels[pixel * 4 + 3] > 240 { filled += 1 }
            if pixels[pixel * 4 + 3] == 0 { clear += 1 }
        }
        precondition(filled > 1000 && clear > 20)
        var checksum: UInt64 = 1469598103934665603
        for index in 0..<(48 * 40 * 4) {
            checksum = (checksum ^ UInt64(pixels[index])) &* 1099511628211
        }
        print("PUBLIC MASK PIXELS PASS", filled, clear, "checksum", String(checksum, radix: 16))
    }
}
