import AppKit
import ImageIO
import Darwin

func require(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("ICNS FAIL \(message)\n", stderr)
        exit(21)
    }
}

@main
struct Main {
    static func main() {
        _ = NSApplication.shared
        let directory = CommandLine.arguments[1]
        let kinds: [(String, Int, Int)] = [
            ("icp4", 16, 1), ("icp5", 32, 1), ("icp6", 64, 1),
            ("ic07", 128, 1), ("ic08", 256, 1), ("ic09", 512, 1),
            ("ic10", 1024, 2), ("ic11", 32, 2), ("ic12", 64, 2),
            ("ic13", 256, 2), ("ic14", 512, 2)
        ]

        for (kind, size, scale) in kinds {
            autoreleasepool {
                let data = try! Data(contentsOf: URL(fileURLWithPath: directory + "/" + kind + ".icns"))
                guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                    require(false, kind + " source")
                    return
                }
                require(CGImageSourceGetCount(source) >= 1, kind + " count")
                guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                    require(false, kind + " image")
                    return
                }
                require(image.width == size && image.height == size, kind + " pixels")
                let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)! as NSDictionary
                require((properties[kCGImagePropertyDPIWidth] as! NSNumber).intValue == 72 * scale, kind + " DPI")
                let reps = NSBitmapImageRep.imageReps(with: data)
                require(!reps.isEmpty, kind + " reps")
                require(reps[0].size.width == CGFloat(size / scale), kind + " logical size")
                var rgba = [UInt8](repeating: 0, count: size * size * 4)
                rgba.withUnsafeMutableBytes { buffer in
                    let context = CGContext(data: buffer.baseAddress, width: size, height: size,
                        bitsPerComponent: 8, bytesPerRow: size * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
                }
                require(rgba[0] == 255 && rgba[1] == 0 && rgba[2] == 0 && rgba[3] == 255, kind + " red")
                require(rgba[(size - 1) * 4 + 3] == 0, kind + " transparent")
                fputs("ICNS \(kind) PASS\n", stderr)
            }
        }

        let combinedData = try! Data(contentsOf: URL(fileURLWithPath: directory + "/combined.icns"))
        let combined = CGImageSourceCreateWithData(combinedData as CFData, nil)!
        if ProcessInfo.processInfo.environment["POMLET_ICNS_STRICT"] == "1" {
            require(CGImageSourceGetCount(combined) == kinds.count, "combined retained representations")
        }

        let legacyData = try! Data(contentsOf: URL(fileURLWithPath: directory + "/legacy.icns"))
        let legacy = CGImageSourceCreateWithData(legacyData as CFData, nil)!
        require(CGImageSourceGetCount(legacy) > 0, "legacy count")
        require(CGImageSourceCreateImageAtIndex(legacy, 0, nil)!.width == 16, "legacy pixels")

        for name in ["short", "bad-container", "short-chunk", "underflow", "unknown", "truncated-png", "argb", "truncated-rle", "rle-header-only", "rle-red-only", "rle-red-green-only"] {
            let data = try! Data(contentsOf: URL(fileURLWithPath: directory + "/" + name + ".icns"))
            if let source = CGImageSourceCreateWithData(data as CFData, nil) {
                // ARGB support is deliberately outside this PNG feature.
                if name != "argb" && ProcessInfo.processInfo.environment["POMLET_ICNS_STRICT"] == "1" {
                    require(CGImageSourceGetCount(source) == 0, name + " rejected")
                }
            }
        }

        fputs("ICNS PASS\n", stderr)
    }
}
