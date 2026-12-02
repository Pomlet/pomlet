import CoreGraphics
import ArcOracle

@main struct ArcSDK {
    static func main() {
        let center = CGPoint(x: 32, y: 32)
        let identity = CGAffineTransform.identity
        let transform = CGAffineTransform(a: 0.8, b: 0.2, c: -0.1, d: 1.1, tx: 8, ty: 3)
        let cases: [(CGFloat, CGFloat, CGFloat, Bool, CGAffineTransform, Bool)] = [
            (12, 0, .pi / 2, false, identity, false),
            (12, 0, .pi / 2, true, identity, false),
            (9, -.pi / 3, .pi * 1.8, false, transform, true),
            (8, 0, .pi * 2, false, identity, false),
            (-0.25, 0.4, 4.6, true, identity, false),
        ]
        for (radius, start, end, clockwise, transform, seeded) in cases {
            let path = CGMutablePath()
            if seeded { PomletArcSeed(path) }
            path.addArc(center: center, radius: radius, startAngle: start,
                        endAngle: end, clockwise: clockwise, transform: transform)
            precondition(PomletArcCheck(path, center, radius, start, end, clockwise, transform, seeded))
        }
        // Exercise the SDK's default transform argument independently.
        let path = CGMutablePath()
        path.addArc(center: center, radius: 5, startAngle: 0, endAngle: .pi, clockwise: false)
        precondition(PomletArcCheck(path, center, 5, 0, .pi, false, identity, false))
        print("COREGRAPHICS SDK ARC PASS")
    }
}
