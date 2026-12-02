import AppKit
import SwiftUI

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<SymbolRenderingMode>.size == 1)
        precondition(MemoryLayout<SymbolRenderingMode>.stride == 1)
        precondition(MemoryLayout<SymbolRenderingMode>.alignment == 1)
        precondition(MemoryLayout<SymbolRenderingMode?>.size == 1)
        let modes: [SymbolRenderingMode?] = [.monochrome, .multicolor, .hierarchical, .palette, nil]
        let copies = [modes, modes]
        for (index, mode) in copies[1].enumerated() {
            withUnsafeBytes(of: mode) { precondition($0[0] == (index == 4 ? 8 : UInt8(index))) }
        }
        let symbol = Image(systemName: "star.fill")
        let palette = symbol.symbolRenderingMode(.palette)
        precondition(symbol != symbol.symbolRenderingMode(nil))
        precondition(palette == symbol.symbolRenderingMode(.palette))
        precondition(palette.symbolRenderingMode(.palette) != palette)
        precondition(palette.symbolRenderingMode(.monochrome) != symbol.symbolRenderingMode(.monochrome))
        precondition(palette.resizable() != symbol.resizable().symbolRenderingMode(.palette))
        precondition(palette.symbolRenderingMode(nil) != symbol.symbolRenderingMode(nil))

        weak var released: NSImage?
        autoreleasepool {
            let context = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            let bitmap = context.makeImage()!
            let native = NSImage(cgImage: bitmap, size: NSSize(width: 2, height: 2))
            released = native
            let image = Image(nsImage: native)
            let modified = modes.map { image.symbolRenderingMode($0) }
            let imageCopies = [modified, modified]
            let host = NSHostingController(rootView: imageCopies[1][0])
            host.view.frame = NSRect(x: 0, y: 0, width: 24, height: 24)
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            #if POMLET_DARLING
            @MainActor func fields(_ view: NSView) -> [NSImageView] {
                (view as? NSImageView).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            let field = fields(host.view).first!
            precondition(field.image === native, "symbol mode preserves the bitmap source")
            #endif
            for replacement in imageCopies[0] {
                host.rootView = replacement
                host.view.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
                #if POMLET_DARLING
                precondition(fields(host.view).first === field)
                precondition(field.image === native)
                #endif
            }
            let pixelData = bitmap.dataProvider!.data!
            precondition(CFDataGetLength(pixelData) == 16)
            let bytes = CFDataGetBytePtr(pixelData)!
            precondition(bytes[0] == 255 && bytes[1] == 0 && bytes[2] == 0 && bytes[3] == 255)
            precondition(released != nil)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil, "image copies and host release the bitmap source")
        fputs("Symbol rendering SDK metadata, nil encoding, provider order, bitmap source and host lifecycle: PASS; SF Symbol rendering effects pending\n", stderr)
        fflush(stderr)
    }
}
