import AppKit

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let cg = CGContext(data: nil, width: 48, height: 40, bitsPerComponent: 8,
                           bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let outer = NSGraphicsContext.current
        var palette: [CGColor] = []
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = NSAppearance(named: name)!
            appearance.performAsCurrentDrawingAppearance {
                let colors: [NSColor] = [.labelColor, .secondaryLabelColor, .tertiaryLabelColor, .quaternaryLabelColor, .windowBackgroundColor]
                for color in colors {
                    let before = color.cgColor
                    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
                    let bitmap = color.cgColor
                    cg.saveGState()
                    cg.translateBy(x: 0, y: 40)
                    cg.scaleBy(x: 1, y: -1)
                    cg.clip(to: CGRect(x: 0, y: 0, width: 48, height: 40))
                    let transformed = color.cgColor
                    cg.restoreGState()
                    NSGraphicsContext.current = outer
                    precondition(before == bitmap)
                    precondition(bitmap == transformed)
                    palette.append(bitmap)
                }
            }
        }
        precondition(palette[0] != palette[5], "appearance must actually change foreground")
        precondition(NSGraphicsContext.current === outer)
        print("SYSTEM COLOR CONTEXT PASS light/dark bitmap flip clip resolution and caller restoration")
    }
}
