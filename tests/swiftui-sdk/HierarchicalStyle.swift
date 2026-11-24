import SwiftUI
import AppKit

@main struct HierarchyProbe {
    @MainActor static func main() {
        precondition(MemoryLayout<HierarchicalShapeStyle>.size == 4)
        precondition(MemoryLayout<HierarchicalShapeStyle>.alignment == 4)
        let styles: [HierarchicalShapeStyle] = [.primary,.secondary,.tertiary,.quaternary,.quinary]
        for (index,style) in styles.enumerated() {
            precondition(withUnsafeBytes(of: style) { $0.load(as: UInt32.self) } == UInt32(index))
        }
        let overlay = _OverlayStyleModifier(style: HierarchicalShapeStyle.secondary, ignoresSafeAreaEdges: [.top,.leading])
        precondition(overlay.ignoresSafeAreaEdges == [.top,.leading])
        precondition(MemoryLayout<_OverlayStyleModifier<HierarchicalShapeStyle>>.size == 5)
        precondition(MemoryLayout<_OverlayStyleModifier<HierarchicalShapeStyle>>.stride == 8)
        let erased = AnyView(Rectangle().fill(.secondary).overlay(HierarchicalShapeStyle.tertiary))
        withExtendedLifetime(erased) {}
        print("HierarchicalStyle SDK PASS")
    }
}
