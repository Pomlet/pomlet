import AppKit
import ImageIO
import Darwin

@main
struct Main {
    static func main() {
        _ = NSApplication.shared
        for path in CommandLine.arguments.dropFirst() {
            autoreleasepool {
                let data = try! Data(contentsOf: URL(fileURLWithPath: path))
                let source = CGImageSourceCreateWithData(data as CFData, nil)!
                let count = CGImageSourceGetCount(source)
                precondition(count > 0)
                fputs("ICON \(URL(fileURLWithPath: path).lastPathComponent) count=\(count)\n", stderr)
                for index in 0..<count {
                    let image = CGImageSourceCreateImageAtIndex(source, index, nil)!
                    let n = image.width * image.height
                    var rgba = [UInt8](repeating: 0, count: n * 4)
                    rgba.withUnsafeMutableBytes { buffer in
                        let context = CGContext(data: buffer.baseAddress, width: image.width,
                            height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                    }
                    var visible = 0
                    var clear = 0
                    var sum: UInt64 = 0
                    for pixel in 0..<n {
                        if rgba[pixel * 4 + 3] > 0 { visible += 1 } else { clear += 1 }
                        for component in 0..<4 { sum += UInt64(rgba[pixel * 4 + component]) }
                    }
                    precondition(visible > 0)
                    if !path.hasSuffix("TEXT.icns") {
                        precondition(clear > 0)
                    }
                    let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil)! as NSDictionary
                    let dpi = (props[kCGImagePropertyDPIWidth] as? NSNumber)?.intValue ?? 72
                    fputs("REP \(image.width)x\(image.height) dpi=\(dpi) visible=\(visible) clear=\(clear) sum=\(sum)\n", stderr)
                }
                let image = NSImage(data: data)!
                precondition(!image.representations.isEmpty)
                fputs("NSIMAGE reps=\(image.representations.count) size=\(image.size)\n", stderr)
            }
        }
        fputs("ACTUAL ICONS PASS\n", stderr)
    }
}
