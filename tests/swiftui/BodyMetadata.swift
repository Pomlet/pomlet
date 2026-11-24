@testable import SwiftUI
import AppKit
@main struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Namespace>.size == 8 && MemoryLayout<Namespace.ID>.size == 8)
        precondition(MemoryLayout<Animation>.size == 8 && MemoryLayout<AnyTransition>.size == 8)
        precondition(MemoryLayout<_AnimationModifier<Bool>>.size == 9)
        precondition(MemoryLayout<_InsetViewModifier<Color>>.size == 40)
        let namespace = Namespace()
        precondition(namespace.wrappedValue != namespace.wrappedValue)
        let host = NSHostingController(rootView: Color.blue.animation(.linear(duration: 0.2), value: true).transition(.opacity))
        let child = host.view.subviews[0]
        host.rootView = Color.red.animation(nil, value: false).transition(.identity)
        precondition(host.view.subviews[0] === child)
        let inset = _InsetViewModifier(content: Color.red, edge: .bottom, regions: .container, spacing: 4, alignmentKey: AlignmentKey(bits: 0))
        precondition(inset.properties.regions == .container && inset.properties.spacing == 4 && inset.properties.edge == .bottom)
        print("Transition/animation/inset/namespace values and transparent modifier updates: PASS")
    }
}
