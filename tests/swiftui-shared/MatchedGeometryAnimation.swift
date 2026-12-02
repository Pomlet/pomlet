#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
import AppKit

final class Recorder {
    var source: NSView?
    var destination: NSView?
}
struct Marker: NSViewControllerRepresentable {
    let recorder: Recorder
    let source: Bool
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: .zero)
        if source { recorder.source = controller.view }
        else { recorder.destination = controller.view }
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
}
func fixed<V: View>(_ view: V, width: CGFloat, height: CGFloat) -> some View {
    view.frame(width:width,height:height,alignment:.center)
}
struct Scene: View {
    let recorder: Recorder
    let properties: MatchedGeometryProperties
    let anchor: UnitPoint
    @Namespace var namespace

    var body: some View {
        let source = fixed(Marker(recorder:recorder,source:true).matchedGeometryEffect(id:1,in:namespace),width:40,height:20)
        let destination = fixed(Marker(recorder:recorder,source:false).matchedGeometryEffect(id:1,in:namespace,properties:properties,anchor:anchor,isSource:false),width:80,height:40)
        return fixed(HStack(spacing:40) { TupleView((source,destination)) },width:240,height:120)
    }
}
struct AnimatedScene: View {
    let recorder: Recorder
    let width: CGFloat
    @Namespace var namespace
    var body: some View {
        let source = fixed(Marker(recorder:recorder,source:true).matchedGeometryEffect(id:1,in:namespace),width:width,height:20)
        let destination = fixed(Marker(recorder:recorder,source:false).matchedGeometryEffect(id:1,in:namespace,isSource:false),width:80,height:40)
        return fixed(HStack(spacing:40) { TupleView((source,destination)) },width:240,height:120)
            .animation(.linear(duration:0.2),value:width)
    }
}
@main struct AnimatedMatchedProbe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let recorder = Recorder()
        let host = NSHostingController(rootView:AnimatedScene(recorder:recorder,width:40))
        host.view.frame = CGRect(x:0,y:0,width:240,height:120)
        let window = NSWindow(contentRect:host.view.frame,styleMask:[],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.contentView = host.view
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.02))
        func rect() -> CGRect { recorder.destination!.convert(recorder.destination!.bounds,to:host.view) }
        let before = rect()
        precondition(before == CGRect(x:40,y:50,width:40,height:20))
        host.rootView = AnimatedScene(recorder:recorder,width:80)
        host.view.layoutSubtreeIfNeeded()
        precondition(rect() == before)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.09))
        let middle = rect()
        precondition(middle.minX > 20 && middle.minX < 40)
        precondition(middle.width > 40 && middle.width < 80)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.16))
        precondition(rect() == CGRect(x:20,y:50,width:80,height:20))
        precondition(rect() == recorder.source!.convert(recorder.source!.bounds,to:host.view))
        window.contentView = NSView(frame:.zero)
        window.close()
        print("PUBLIC MATCHED ANIMATION INITIAL INTERMEDIATE FINAL WORLD FRAME PASS")
    }
}
