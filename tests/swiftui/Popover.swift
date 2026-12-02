@testable import SwiftUI
import Foundation

@main private struct ProbeMain {
    static func main() {
        struct Item: Identifiable { let id: Int }
        func modifier<V: View, C: View>(_ view: V, _: C.Type) -> PopoverModifier<C> {
            (view as! ModifiedContent<Text, PopoverModifier<C>>).modifier
        }
        precondition(MemoryLayout<Anchor<CGRect>.Source>.size == MemoryLayout<UnsafeRawPointer>.size)
        var shown = true
        let isPresented = Binding(get: { shown }, set: { shown = $0 })
        let plain = modifier(Text("A").popover(isPresented: isPresented, arrowEdge: .bottom) { Text("B") }, Text.self)
        precondition(plain.arrowEdges == .bottom && plain.isPresented.wrappedValue)
        guard case .rect = plain.attachmentAnchor else { preconditionFailure() }
        let core = modifier(Text("A").popoverCore(isPresented: isPresented, attachmentAnchor: .point(.center), isDetachable: true) { Text("B") }, Text.self)
        precondition(core.arrowEdges == nil)
        var item: Item? = Item(id: 3)
        let itemBinding = Binding(get: { item }, set: { item = $0 })
        let byItem = modifier(Text("A").popoverCore(item: itemBinding) { _ in Text("B") }, Text?.self)
        precondition(byItem.isPresented.wrappedValue && byItem.content() != nil)
        byItem.isPresented.wrappedValue = false
        precondition(item == nil && !byItem.isPresented.wrappedValue && byItem.content() == nil)
        print("Popover modifiers keep their presentation state, anchor and arrow edges: PASS")
    }
}
