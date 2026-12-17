import SwiftUI
import AppKit
import Darwin

// Path's element-by-element construction (https://developer.apple.com/documentation/swiftui/path): move(to:),
// addLine(to:), addCurve(to:control1:control2:), closeSubpath() and addPath(_:transform:). Path is a value type, so
// a copy keeps its elements when the original is extended.

private var failed = false

private func expect(_ ok: Bool, _ message: String) {
    if !ok { fputs("FAIL \(message)\n", stderr); failed = true }
}

@main private struct Main {
    static func main() {
        var triangle = Path()
        triangle.move(to: CGPoint(x: 10, y: 10))
        triangle.addLine(to: CGPoint(x: 50, y: 10))
        let open = triangle
        triangle.addLine(to: CGPoint(x: 30, y: 40))
        triangle.closeSubpath()
        expect(triangle.boundingRect == CGRect(x: 10, y: 10, width: 40, height: 30), "triangle bounds \(triangle.boundingRect)")
        expect(open.boundingRect == CGRect(x: 10, y: 10, width: 40, height: 0), "copy changed: \(open.boundingRect)")
        expect(triangle.cgPath.contains(CGPoint(x: 30, y: 20)), "closed triangle does not contain its centre")

        var curve = Path()
        curve.move(to: .zero)
        curve.addCurve(to: CGPoint(x: 100, y: 0), control1: CGPoint(x: 0, y: 60), control2: CGPoint(x: 100, y: 60))
        let bounds = curve.boundingRect
        expect(bounds.minX == 0 && bounds.maxX == 100 && abs(bounds.maxY - 45) < 0.5, "curve bounds \(bounds)")

        var combined = Path()
        combined.addPath(triangle, transform: CGAffineTransform(translationX: 100, y: 0))
        expect(combined.boundingRect == CGRect(x: 110, y: 10, width: 40, height: 30), "added path bounds \(combined.boundingRect)")

        precondition(!failed)
        print("PATH BUILDING PASS")
    }
}
