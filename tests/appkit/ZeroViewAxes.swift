import AppKit

@main private struct Main {
    @MainActor static func main() {
        for size in [CGSize(width: 0, height: 40), CGSize(width: 60, height: 0), .zero] {
            let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
            let container = NSView(frame: CGRect(origin: CGPoint(x: 100, y: 80), size: size))
            let child = NSView(frame: CGRect(x: 0, y: -40, width: 120, height: 80))
            root.addSubview(container)
            container.addSubview(child)

            let rect = child.convert(child.bounds, to: root)
            precondition(rect == CGRect(x: 100, y: 40, width: 120, height: 80), "zero axis conversion \(size): \(rect)")
            let point = child.convert(CGPoint(x: 12, y: 20), to: root)
            precondition(point == CGPoint(x: 112, y: 60), "zero axis point conversion")
            precondition(child.convert(point, from: root) == CGPoint(x: 12, y: 20), "inverse zero axis conversion")
        }
        fputs("ZERO VIEW AXES COORDINATE CONVERSION PASS\n", stderr)
    }
}
