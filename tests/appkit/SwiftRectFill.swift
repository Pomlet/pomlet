import AppKit
import Darwin

@main struct Run {
    @MainActor static func main() {
        _ = NSApplication.shared
        let handle = dlopen(nil, RTLD_NOW)!
        defer { dlclose(handle) }
        let symbol = "$sSo6CGRectV6AppKitE4fill5usingySo22NSCompositingOperationV_tF"
        let pointer = dlsym(handle, symbol)!
        var info = Dl_info()
        precondition(dladdr(pointer, &info) != 0)
        let owner = String(cString: info.dli_fname)
        fputs("RECT FILL OWNER \(owner)\n", stderr)

        var pixels = [UInt8](repeating: 0, count: 32 * 32 * 4)
        pixels.withUnsafeMutableBytes { storage in
            let cg = CGContext(data: storage.baseAddress, width: 32, height: 32,
                               bitsPerComponent: 8, bytesPerRow: 128,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            cg.setFillColor(NSColor.blue.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
            defer { NSGraphicsContext.current = previous }
            NSColor.red.setFill()
            CGRect(x: 8, y: 8, width: 16, height: 16).fill(using: .copy)
        }
        func pixel(_ x: Int, _ y: Int) -> [UInt8] {
            let offset = (y * 32 + x) * 4
            return Array(pixels[offset..<offset + 4])
        }
        fputs("RECT FILL COPY center=\(pixel(16, 16)) border=\(pixel(7, 16))\n", stderr)
        precondition(pixel(16, 16) == [255, 0, 0, 255])
        precondition(pixel(7, 16) == [0, 0, 255, 255])
        precondition(pixel(8, 16) == [255, 0, 0, 255])
        precondition(pixel(23, 16) == [255, 0, 0, 255])
        precondition(pixel(24, 16) == [0, 0, 255, 255])

        pixels.withUnsafeMutableBytes { storage in
            let cg = CGContext(data: storage.baseAddress, width: 32, height: 32,
                               bitsPerComponent: 8, bytesPerRow: 128,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            cg.setFillColor(NSColor.blue.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
            defer { NSGraphicsContext.current = previous }
            NSColor.red.withAlphaComponent(0.5).setFill()
            CGRect(x: 8, y: 8, width: 16, height: 16).fill(using: .sourceOver)
        }
        let mixed = pixel(16, 16)
        fputs("RECT FILL SOURCE OVER center=\(mixed)\n", stderr)
        precondition(abs(Int(mixed[0]) - 128) <= 1)
        precondition(mixed[1] == 0)
        precondition(abs(Int(mixed[2]) - 128) <= 1 && mixed[3] == 255)
        precondition(owner.contains("AppKit.framework/") || owner.contains("libswiftAppKit.dylib"))
        fputs("SWIFT RECT FILL OWNER/COPY/SOURCE OVER PASS\n", stderr)
    }
}
