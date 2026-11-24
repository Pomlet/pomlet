import AppKit
import SwiftUI
private struct CustomTransitionTrait: _ViewTraitKey {
    static var defaultValue: ContentTransition { .identity }
}
private struct Composite: View {
    @Namespace var namespace
    var body: some View { Color.blue.animation(.linear(duration: 0.2), value: true).modifier(_TraitWritingModifier<CustomTransitionTrait>(value: .opacity)) }
}
@main private struct Probe {
    static func bodyType<V: View>(_: V.Type) -> Any.Type { V.Body.self }
    @MainActor static func main() {
        fputs("Body metadata ENTER\n", stderr)
        _ = NSApplication.shared
        let type = bodyType(Composite.self)
        print("Resolved associated Body:", type)
        precondition(MemoryLayout<Namespace>.size == 8 && MemoryLayout<Namespace.ID>.size == 8)
        precondition(MemoryLayout<Animation>.size == 8 && MemoryLayout<AnyTransition>.size == 8)
        precondition(MemoryLayout<_AnimationModifier<Bool>>.size == 9)
        precondition(MemoryLayout<_InsetViewModifier<Color>>.size == 40)
        let namespace = Namespace()
        precondition(namespace.wrappedValue != namespace.wrappedValue)
        let modifier = _AnimationModifier(animation: Animation.linear(duration: 0.2), value: true)
        precondition(modifier.value && modifier.animation == Animation.linear(duration: 0.2))
        let trait = _TraitWritingModifier<CustomTransitionTrait>(value: .numericText(countsDown: true))
        precondition(trait.value == .numericText(countsDown: true))
        precondition(trait.value != .identity)
        let host = NSHostingController(rootView: Composite().body)
        precondition(host.view.subviews.count == 1)
        print("SDK transition/animation/inset/namespace metadata, constructors and associated Body: PASS")
    }
}
