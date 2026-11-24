import CoreGraphics
import Foundation

private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
private func color(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) -> CGColor {
    CGColor(colorSpace: sRGB, components: [red, green, blue, alpha])!
}
private func context() -> CGContext {
    CGContext(data: nil, width: 50, height: 50, bitsPerComponent: 8, bytesPerRow: 0,
              space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
private func rgba(_ c: CGContext, _ x: Int, _ y: Int) -> [UInt8] {
    let bytes = c.data!.assumingMemoryBound(to: UInt8.self)
    return (0..<4).map { bytes[y * c.bytesPerRow + x * 4 + $0] }
}
private func shadow(_ c: CGContext, blur: CGFloat = 0, opacity: CGFloat = 1, source: CGFloat = 1) {
    c.setShadow(offset: CGSize(width: 5, height: 3), blur: blur,
                color: color(red: 0, green: 0, blue: 1, alpha: opacity))
    c.beginTransparencyLayer(auxiliaryInfo: nil)
    c.setFillColor(color(red: 1, green: 0, blue: 0, alpha: source))
    c.fill(CGRect(x: 0, y: 0, width: 6, height: 6))
    c.endTransparencyLayer()
}
private func bounds(_ c: CGContext, channel: Int) -> [Int] {
    var xs: [Int] = [], ys: [Int] = []
    for y in 0..<50 { for x in 0..<50 {
        let pixel = rgba(c, x, y)
        if pixel[channel] > 250 && pixel[3] > 250 { xs.append(x); ys.append(y) }
    } }
    precondition(!xs.isEmpty, "shadow/source must contain opaque pixels")
    return [xs.min()!, xs.max()!, ys.min()!, ys.max()!]
}

@main private struct Main {
    static func main() {
        let expected = [([20,25,24,29], [25,30,21,26]), ([20,31,18,29], [25,36,15,26]), ([14,19,24,29], [19,24,21,26])]
        for (index, transform) in [(CGFloat(1), CGFloat(0)), (2,0), (CGFloat(1),CGFloat.pi/2)].enumerated() {
            let c = context()
            c.translateBy(x: 20, y: 20); c.scaleBy(x: transform.0, y: transform.0); c.rotate(by: transform.1)
            shadow(c)
            precondition(bounds(c, channel: 0) == expected[index].0)
            precondition(bounds(c, channel: 2) == expected[index].1)
        }
        let nativeRows = [[0,0,0,14,114,128,128,128,128,114,14,0,0,0,0],
                          [0,0,7,38,90,121,128,128,121,90,38,7,0,0,0],
                          [4,11,25,45,68,88,98,98,88,68,45,25,11,4,0]]
        for (index, blur) in [CGFloat(1),2,4].enumerated() {
            let c = context()
            c.translateBy(x: 20, y: 20)
            c.setShadow(offset: CGSize(width: 10, height: 0), blur: blur,
                        color: color(red: 0, green: 0, blue: 1, alpha: 1))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.setFillColor(color(red: 1, green: 0, blue: 0, alpha: 0.5))
            c.fill(CGRect(x: 0, y: 0, width: 6, height: 6))
            c.endTransparencyLayer()
            // Quartz and the retained Gaussian kernel differ in finite support and
            // byte quantization. Preserve the measured maximum, rather than claiming
            // identical pixels. Zero blur/CTM and alpha checks above/below are exact.
            let tolerance = index == 2 ? 3 : (index == 0 ? 0 : 1)
            for (x, native) in zip(26...40, nativeRows[index]) {
                let pixel = rgba(c, x, 26)
                precondition(abs(Int(pixel[3]) - native) <= tolerance)
                precondition(abs(Int(pixel[2]) - Int(pixel[3])) <= 1)
            }
        }
        let alpha = context()
        alpha.translateBy(x: 20, y: 20)
        shadow(alpha, opacity: 0.5, source: 0.5)
        let alphaPixel = rgba(alpha, 30, 22)
        precondition(alphaPixel[0] == 0 && alphaPixel[1] == 0 && alphaPixel[2] == alphaPixel[3])
        precondition(abs(Int(alphaPixel[3]) - 64) <= 1)
        let clip = context()
        clip.clip(to: CGRect(x: 20, y: 20, width: 8, height: 8))
        clip.translateBy(x: 20, y: 20); shadow(clip)
        precondition(rgba(clip, 30, 22) == [0,0,0,0])
        fputs("SHADOW CG ZERO CTM BLUR ALPHA CLIP PASS\n", stderr)
    }
}
