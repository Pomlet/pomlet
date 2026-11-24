@testable import SwiftUI
import AppKit

private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    weak var view: NSView?
}

@MainActor private final class MaskPaintView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.5).setFill()
        NSBezierPath(rect: bounds).fill()
    }
}

private struct Child: NSViewControllerRepresentable {
    let counts: Counts
    var size = CGSize(width: 8, height: 4)
    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = MaskPaintView(frame: CGRect(x: 0, y: 0, width: 8, height: 4))
        counts.view = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {
        counts.updated += 1
        controller.view.setFrameSize(size)
    }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Counts) { coordinator.dismantled += 1 }
    func makeCoordinator() -> Counts { counts }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_MaskEffect<Color>>.size == MemoryLayout<Color>.size)
        precondition(MemoryLayout<_MaskAlignmentEffect<Color>>.size == MemoryLayout<Alignment>.size + MemoryLayout<Color>.size)
        let content = Counts(), mask = Counts()
        var controller: NativeMaskController? = NativeMaskController()
        controller!.view.setFrameSize(CGSize(width: 16, height: 8))
        controller!.update(content: Child(counts: content), mask: Child(counts: mask), alignment: Alignment(horizontal: .leading, vertical: .center))
        let container = controller!.view as! NativeMaskContainer
        let firstContent = content.view!, firstMask = mask.view!
        precondition(container.subviews.count == 1 && container.subviews[0] === firstContent, "mask is retained offscreen")
        precondition(firstMask.frame == CGRect(x: 0, y: 2, width: 8, height: 4))
        precondition(firstContent.frame == container.bounds)
        let image = container.maskImage()!
        var pixels = [UInt8](repeating: 0, count: 16 * 8 * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress!, width: 16, height: 8, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.interpolationQuality = .none
            context.clip(to: CGRect(x: 0, y: 0, width: 16, height: 8), mask: image)
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 16, height: 8))
        }
        for y in 0..<8 {
            for x in 0..<16 {
                let alpha = pixels[y * 64 + x * 4 + 3]
                if x < 8 && y >= 2 && y < 6 { precondition(alpha >= 127 && alpha <= 128) }
                else { precondition(alpha == 0) }
            }
        }
        controller!.update(content: Child(counts: content), mask: Child(counts: mask), alignment: Alignment(horizontal: .trailing, vertical: .center))
        precondition(content.view === firstContent && mask.view === firstMask)
        precondition(content.made == 1 && mask.made == 1)
        precondition(content.updated == 2 && mask.updated == 2)
        precondition(firstMask.frame == CGRect(x: 8, y: 2, width: 8, height: 4))
        controller!.update(content: Child(counts: content), mask: Child(counts: mask, size: CGSize(width: 6, height: 2)), alignment: Alignment(horizontal: .trailing, vertical: .center))
        precondition(mask.view === firstMask && mask.made == 1)
        precondition(firstMask.frame == CGRect(x: 10, y: 3, width: 6, height: 2), "same-type size updates retain mask identity")
        controller!.view.setFrameSize(CGSize(width: 20, height: 10))
        precondition(firstMask.frame == CGRect(x: 14, y: 4, width: 6, height: 2))
        controller!.update(content: Child(counts: content), mask: LinearGradient(colors: [.black.opacity(0), .black], startPoint: .leading, endPoint: .trailing), alignment: .center)
        precondition(mask.dismantled == 1 && content.dismantled == 0)
        precondition(container.maskView!.frame == container.bounds, "flexible gradient mask receives content bounds")
        let gradientImage = container.maskImage()!
        var gradientPixels = [UInt8](repeating: 0, count: 20 * 10 * 4)
        gradientPixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress!, width: 20, height: 10, bitsPerComponent: 8, bytesPerRow: 80, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(gradientImage, in: CGRect(x: 0, y: 0, width: 20, height: 10))
        }
        precondition(gradientPixels[5 * 80 + 1 * 4 + 3] < 30)
        precondition(gradientPixels[5 * 80 + 18 * 4 + 3] > 225)
        precondition(gradientPixels[5 * 80 + 10 * 4 + 3] > 120 && gradientPixels[5 * 80 + 10 * 4 + 3] < 145)
        controller!.update(content: Child(counts: content), mask: EmptyView(), alignment: .center)
        precondition(mask.dismantled == 1 && content.dismantled == 0)
        let emptyImage = container.maskImage()!
        var emptyPixels = [UInt8](repeating: 0, count: 20 * 10 * 4)
        emptyPixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress!, width: 20, height: 10, bitsPerComponent: 8, bytesPerRow: 80, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(emptyImage, in: CGRect(x: 0, y: 0, width: 20, height: 10))
        }
        precondition(emptyPixels.allSatisfy { $0 == 0 }, "empty mask renders transparent pixels")
        container.rendering = true
        precondition(container.maskImage() == nil, "recursive mask image acquisition fails closed")
        container.rendering = false
        container.setFrameSize(.zero)
        precondition(container.maskImage() == nil, "empty bounds fail closed")
        controller!.dismantle()
        precondition(content.dismantled == 1 && mask.dismantled == 1)
        precondition(container.subviews.isEmpty && container.maskView == nil)
        controller = nil
        precondition(content.dismantled == 1 && mask.dismantled == 1, "cleanup happens once")
        weak var releasedContent: Counts?
        weak var releasedMask: Counts?
        weak var releasedMaskView: NSView?
        let retainedController = NativeMaskController()
        autoreleasepool {
            do {
                let contentCounts = Counts(), maskCounts = Counts()
                releasedContent = contentCounts
                releasedMask = maskCounts
                retainedController.update(content: Child(counts: contentCounts), mask: Child(counts: maskCounts), alignment: .center)
                releasedMaskView = maskCounts.view
            }
            precondition(releasedContent != nil && releasedMask != nil && releasedMaskView != nil)
            retainedController.dismantle()
        }
        precondition(releasedContent == nil && releasedMask == nil && releasedMaskView == nil, "mask/content coordinators and detached view release together")
        print("Mask owned PASS")
    }
}
