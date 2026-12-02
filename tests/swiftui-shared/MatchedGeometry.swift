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
@main struct MatchedGeometryProbe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let id = Namespace().wrappedValue
        let effect = _MatchedGeometryEffect(id:1,namespace:id,properties:.position,anchor:.topLeading,isSource:false)
        precondition(MemoryLayout<_MatchedGeometryEffect<Int>>.size == 41)
        precondition(MemoryLayout<_MatchedGeometryEffect<Int>>.stride == 48)
        precondition(MemoryLayout<_MatchedGeometryEffect<Int>>.offset(of:\.namespace) == 8)
        precondition(MemoryLayout<_MatchedGeometryEffect<Int>>.offset(of:\.args) == 16)
        precondition(effect.id == 1 && effect.namespace == id && effect.args.properties == .position)
        precondition(effect.args.anchor == .topLeading && !effect.args.isSource)
        precondition(MatchedGeometryProperties.position.rawValue == 1)
        precondition(MatchedGeometryProperties.size.rawValue == 2)
        precondition(MatchedGeometryProperties.frame.rawValue == 3)
        for properties: MatchedGeometryProperties in [.frame,.position,.size,[]] {
            for anchor: UnitPoint in [.center,.topLeading,.bottomTrailing] {
                let recorder = Recorder()
                let host = NSHostingController(rootView:Scene(recorder:recorder,properties:properties,anchor:anchor))
                host.view.frame = CGRect(x:0,y:0,width:240,height:120)
                let window = NSWindow(contentRect:host.view.frame,styleMask:[],backing:.buffered,defer:false)
                window.isReleasedWhenClosed = false
                window.contentView = host.view
                host.view.layoutSubtreeIfNeeded()
                RunLoop.main.run(until:Date(timeIntervalSinceNow:0.01))
                let source = recorder.source!.convert(recorder.source!.bounds,to:host.view)
                let destination = recorder.destination!.convert(recorder.destination!.bounds,to:host.view)
                let size = properties.contains(.size) ? source.size : CGSize(width:80,height:40)
                var origin = CGPoint(x:120,y:40)
                if properties.contains(.position) {
                    let sourcePoint = CGPoint(x:source.midX,y:source.midY)
                    let vertical = host.view.isFlipped ? anchor.y : 1-anchor.y
                    origin = CGPoint(x:sourcePoint.x-size.width*anchor.x,y:sourcePoint.y-size.height*vertical)
                } else if !host.view.isFlipped, properties.contains(.size) {
                    origin.y += 40-size.height
                }
                let expected = CGRect(origin:origin,size:size)
                precondition(abs(Double(destination.minX-expected.minX)) < 0.01)
                precondition(abs(Double(destination.minY-expected.minY)) < 0.01)
                precondition(destination.size == expected.size)
                window.contentView = NSView(frame:.zero)
                window.close()
            }
        }
        print("MATCHED GEOMETRY ABI SOURCE ANCHOR POSITION SIZE FRAME PASS")
    }
}
