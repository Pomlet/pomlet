import SwiftUI
import AppKit

@main struct GradientProbe {
    @MainActor static func main() {
        precondition(MemoryLayout<Gradient>.size == 8)
        precondition(MemoryLayout<Gradient.Stop>.size == 16)
        precondition(MemoryLayout<LinearGradient>.size == 40)
        precondition(MemoryLayout<LinearGradient>.stride == 40)
        precondition(Gradient(colors: []).stops.isEmpty)
        precondition(Gradient(colors: [.red]).stops.map(\.location) == [0])
        let source = Gradient(colors: [.red, .blue, .white])
        precondition(source.stops.map(\.location) == [0, 0.5, 1])
        var copy = source
        copy.stops[1].location = 0.75
        precondition(source.stops[1].location == 0.5)
        precondition(copy != source)
        let value = LinearGradient(gradient: copy, startPoint: .topLeading, endPoint: .bottomTrailing)
        let shape: _ShapeView<Rectangle, LinearGradient> = value.body
        precondition(MemoryLayout.size(ofValue: shape) >= MemoryLayout<LinearGradient>.size)
        precondition(Gradient(stops: source.stops) == source)
        print("LinearGradient SDK PASS")
    }
}
