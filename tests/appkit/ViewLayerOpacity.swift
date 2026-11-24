import AppKit
import QuartzCore

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 16, height: 16))
        view.wantsLayer = true
        let layer = view.layer!

        for alpha: CGFloat in [0.5, 1.0, 0.0, 0.25, 1.0] {
            view.alphaValue = alpha
            let direct = layer.opacity
            let boxed = (layer.value(forKey: "opacity") as! NSNumber).doubleValue
            guard direct == Float(alpha) && boxed == Double(alpha) else {
                fputs("VIEW LAYER OPACITY FAIL alpha=\(alpha) direct=\(direct) boxed=\(boxed)\n", stderr)
                exit(21)
            }
            precondition(view.alphaValue == alpha)
            fputs("VIEW LAYER OPACITY alpha=\(alpha) direct=\(direct) boxed=\(boxed)\n", stderr)
        }
        precondition(view.layer === layer, "alpha updates retain backing layer")
        view.wantsLayer = false
        fputs("VIEW ALPHA TO FLOAT LAYER OPACITY SDK DIRECT/KVC AND IDENTITY PASS\n", stderr)
    }
}
