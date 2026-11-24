import SwiftUI
import AppKit

private final class Token: @unchecked Sendable {}
private struct HeldStyle: ShapeStyle {
    let token: Token
    func resolve(in environment: EnvironmentValues) -> Color.Resolved { Color(.sRGB,red:0.2,green:0.4,blue:0.6,opacity:1).resolve(in:environment) }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_ForegroundStyleModifier2<Color,Color>>.size==16)
        var modifier=_ForegroundStyleModifier2(primary:Color.red,secondary:Color.blue)
        let copy=modifier
        modifier.primary = .blue
        modifier.secondary = .red
        precondition(copy.primary==Color.red && copy.secondary==Color.blue)
        weak var weakToken:Token?
        var held:_ForegroundStyleModifier2<HeldStyle,Color>?
        do {let token=Token();weakToken=token;held = .init(primary:HeldStyle(token:token),secondary:.blue)}
        precondition(weakToken != nil)
        var heldCopy=held!
        held=nil
        precondition(weakToken != nil)
        heldCopy.primary=HeldStyle(token:Token())
        precondition(weakToken==nil)
        let host=NSHostingController(rootView:Text("secondary").foregroundStyle(HierarchicalShapeStyle.secondary).foregroundStyle(Color.red,Color.blue))
        let view=host.view
        view.layoutSubtreeIfNeeded()
        host.rootView=Text("updated").foregroundStyle(HierarchicalShapeStyle.secondary).foregroundStyle(Color.blue,Color.red)
        view.layoutSubtreeIfNeeded()
        precondition(host.view===view)
        fputs("FOREGROUND TWO LEVEL SDK ABI ARC HOST PASS\n",stderr);fflush(stderr)
    }
}
