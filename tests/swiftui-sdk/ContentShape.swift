import SwiftUI
import AppKit

private final class Token: @unchecked Sendable {}
private struct HeldShape: Shape {
    let token: Token
    typealias AnimatableData = EmptyAnimatableData
    var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape:self,style:ForegroundStyle()) }
    func path(in rect: CGRect) -> Path { Path(rect) }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_ContentShapeModifier<Rectangle>>.size == 1)
        precondition(MemoryLayout<_ContentShapeModifier<Capsule>>.size == 2)
        precondition(MemoryLayout<_ContentShapeKindModifier<Rectangle>>.size == 16)
        precondition(MemoryLayout<ContentShapeKinds>.size == 8)
        precondition(ContentShapeKinds.interaction.rawValue == 1 && ContentShapeKinds.dragPreview.rawValue == 2 && ContentShapeKinds.focusEffect.rawValue == 16 && ContentShapeKinds.accessibility.rawValue == 64)
        precondition(ContentShapeKinds([.interaction,.accessibility]).contains(.interaction))
        var legacy = _ContentShapeModifier(shape:Capsule(style:.circular))
        precondition(!legacy.eoFill && legacy.shape.style == .circular)
        legacy.eoFill = true
        let copy = legacy
        legacy.shape = Capsule(style:.continuous)
        precondition(copy.eoFill && copy.shape.style == .circular)
        var kind = _ContentShapeKindModifier(shape:Rectangle(),kind:[.interaction,.accessibility])
        precondition(!kind.eoFill && kind.kind.contains(.accessibility))
        kind.kind.remove(.interaction)
        precondition(!kind.kind.contains(.interaction))
        weak var weakToken: Token?
        var stored: _ContentShapeModifier<HeldShape>?
        do {
            let token = Token()
            weakToken = token
            stored = _ContentShapeModifier(shape:HeldShape(token:token),eoFill:true)
        }
        precondition(weakToken != nil && stored!.eoFill)
        var copied = stored!
        stored = nil
        precondition(weakToken != nil)
        copied.shape = HeldShape(token:Token())
        precondition(weakToken == nil)
        let host = NSHostingController(rootView:Color.red.contentShape(RoundedRectangle(cornerRadius:20,style:.circular)))
        let native = host.view
        native.layoutSubtreeIfNeeded()
        host.rootView = Color.blue.contentShape(RoundedRectangle(cornerRadius:10,style:.continuous))
        native.layoutSubtreeIfNeeded()
        precondition(host.view === native)
        let kinds = NSHostingController(rootView:Color.blue.contentShape([.interaction,.accessibility],Rectangle(),eoFill:true))
        kinds.view.layoutSubtreeIfNeeded()
        fputs("CONTENT SHAPE SDK PASS\n",stderr)
        fflush(stderr)
    }
}
