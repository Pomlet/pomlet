@testable import SwiftUI
import AppKit

@MainActor private func rendered(_ view: NSView) -> [UInt8] {
    view.frame = CGRect(x: 0, y: 0, width: 24, height: 24)
    var bytes = [UInt8](repeating: 0, count: 24 * 24 * 4)
    bytes.withUnsafeMutableBytes { buffer in
        let context = CGContext(data: buffer.baseAddress, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 96,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
    }
    return bytes
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<SymbolRenderingMode>.size == 1 && MemoryLayout<SymbolRenderingMode?>.size == 1)
        let modes: [SymbolRenderingMode?] = [.monochrome, .multicolor, .hierarchical, .palette, nil]
        for (index, mode) in modes.enumerated() {
            withUnsafeBytes(of: mode) { precondition($0[0] == (index == 4 ? 8 : UInt8(index))) }
            if let mode { precondition(!((mode as Any) is any Equatable) && !((mode as Any) is any Hashable)) }
        }
        let base = Image(systemName: "star.fill")
        let palette = base.symbolRenderingMode(.palette)
        precondition(base != base.symbolRenderingMode(nil))
        precondition(palette == base.symbolRenderingMode(.palette))
        precondition(palette.symbolRenderingMode(.palette) != palette)
        precondition(palette.symbolRenderingMode(.monochrome) != base.symbolRenderingMode(.monochrome))
        precondition(palette.resizable() != base.resizable().symbolRenderingMode(.palette))
        precondition(palette.symbolRenderingMode(nil) != base.symbolRenderingMode(nil))
        let caps = EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1)
        let wrappedResize = base.resizable(capInsets: caps).symbolRenderingMode(.palette)
        precondition(wrappedResize.provider.effectiveResizing!.0 == caps)
        let explicitlyResized = wrappedResize.resizable(capInsets: EdgeInsets(_all: 0), resizingMode: .tile)
        precondition(explicitlyResized.provider.effectiveResizing!.1 == .tile)
        precondition(base.provider.resolve() == nil && palette.provider.resolve() == nil, "SF rasterization remains unsupported")
        weak var owner: AnyImageProviderBox?
        var retained: [Image]?
        do {
            let original = Image(systemName: "star.fill")
            owner = original.provider
            retained = [original.symbolRenderingMode(nil), original.symbolRenderingMode(.palette).resizable()]
        }
        precondition(owner != nil && retained!.count == 2)
        retained = nil
        precondition(owner == nil, "provider wrappers release their owned base")

        weak var released: NSImage?
        autoreleasepool {
            let context = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            let native = NSImage(cgImage: context.makeImage()!, size: NSSize(width: 2, height: 2))
            released = native
            let image = Image(nsImage: native)
            @MainActor func fields(_ view: NSView) -> [NativeImageView] {
                (view as? NativeImageView).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            let host = NSHostingController(rootView: image.symbolRenderingMode(nil))
            let field = fields(host.view).first!
            let expected = rendered(field)
            precondition(stride(from: 0, to: expected.count, by: 4).contains { expected[$0] > 245 && expected[$0 + 1] == 0 && expected[$0 + 2] == 0 && expected[$0 + 3] > 245 }, "actual bitmap renderer displays red pixels")
            for mode in modes {
                host.rootView = image.symbolRenderingMode(mode)
                precondition(fields(host.view).first === field && field.image === native)
                precondition(rendered(field) == expected, "symbol modes leave bitmap pixels unchanged")
            }
        }
        precondition(released == nil)
        fputs("SymbolRenderingMode owned metadata, nil8, nested provider ownership, resizing, bitmap pixels and lifecycle PASS; SF rendering pending\n", stderr)
        fflush(stderr)
    }
}
