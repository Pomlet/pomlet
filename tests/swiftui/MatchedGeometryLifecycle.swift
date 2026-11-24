@testable import SwiftUI
import AppKit

private struct MatchedMarker: NSViewControllerRepresentable {
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x:0,y:0,width:37,height:23))
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? { CGSize(width:37,height:23) }
}

@main private struct MatchedLifecycleProbe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let root = NSView(frame:CGRect(x:0,y:0,width:400,height:200))
        let window = NSWindow(contentRect:root.frame,styleMask:[],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        root.postsFrameChangedNotifications = false
        window.contentView = root
        let namespace = Namespace().wrappedValue
        let sourceEffect = _MatchedGeometryEffect(id:1,namespace:namespace,properties:.frame,anchor:.center,isSource:true)
        let destinationEffect = _MatchedGeometryEffect(id:1,namespace:namespace,properties:.frame,anchor:.center,isSource:false)
        var source: NativeMatchedController<MatchedMarker,Int>? = NativeMatchedController()
        var destination: NativeMatchedController<MatchedMarker,Int>? = NativeMatchedController()
        source!.configure(content:MatchedMarker(),effect:sourceEffect)
        destination!.configure(content:MatchedMarker(),effect:destinationEffect)
        precondition(destination!.measurePrimary(ProposedViewSize(width:nil,height:nil)) == CGSize(width:37,height:23))
        source!.view.frame = CGRect(x:30,y:40,width:40,height:20)
        destination!.view.frame = CGRect(x:150,y:40,width:80,height:40)
        root.addSubview(source!.view)
        root.addSubview(destination!.view)
        precondition(root.postsFrameChangedNotifications)
        let child = destination!.view.subviews.first!
        func rect() -> CGRect { child.convert(child.bounds,to:root) }
        precondition(rect() == CGRect(x:30,y:40,width:40,height:20))
        NativeMatchedAnimationScope.withAnimation(.linear(duration:0.2)) {
            source!.configure(content:MatchedMarker(),effect:sourceEffect)
            source!.view.frame = CGRect(x:110,y:60,width:60,height:30)
        }
        let initial = rect()
        precondition(initial.minX == 30)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.09))
        let middle = rect()
        precondition(middle.minX > 40 && middle.minX < 100)
        precondition(middle.width > 40 && middle.width < 60)
        // Interrupt from the currently displayed frame, preserving continuity.
        NativeMatchedAnimationScope.withAnimation(.linear(duration:0.15)) {
            source!.configure(content:MatchedMarker(),effect:sourceEffect)
            source!.view.frame = CGRect(x:10,y:20,width:30,height:15)
        }
        let interrupted = rect()
        precondition(abs(Double(interrupted.minX-middle.minX)) < 0.01)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.2))
        precondition(rect() == CGRect(x:10,y:20,width:30,height:15))
        NativeMatchedAnimationScope.withAnimation(.linear(duration:1)) {
            source!.configure(content:MatchedMarker(),effect:sourceEffect)
            source!.view.frame = CGRect(x:200,y:20,width:30,height:15)
        }
        destination!.view.removeFromSuperview()
        precondition(child.frame == destination!.view.bounds)
        let detached = child.frame
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.05))
        precondition(child.frame == detached)
        root.addSubview(destination!.view)
        precondition(rect() == CGRect(x:200,y:20,width:30,height:15))
        source!.stopMatching()
        precondition(root.postsFrameChangedNotifications)
        precondition(child.frame == destination!.view.bounds)
        weak var weakSource = source
        weak var weakDestination = destination
        source!.view.removeFromSuperview()
        destination!.stopMatching()
        precondition(!root.postsFrameChangedNotifications)
        destination!.view.removeFromSuperview()
        source!.removeLayers()
        destination!.removeLayers()
        source = nil
        destination = nil
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.02))
        precondition(weakSource == nil && weakDestination == nil)
        do {
            let nestedSourceEffect = _MatchedGeometryEffect(id:2,namespace:namespace,properties:.frame,anchor:.center,isSource:true)
            let nestedEffect = _MatchedGeometryEffect(id:2,namespace:namespace,properties:.frame,anchor:.center,isSource:false)
            let source = NativeMatchedController<MatchedMarker,Int>()
            let destination = NativeMatchedController<NativeMatchedContent<MatchedMarker,Int>,Int>()
            source.configure(content:MatchedMarker(),effect:nestedSourceEffect)
            destination.configure(content:NativeMatchedContent(content:MatchedMarker(),effect:nestedEffect),effect:nestedEffect)
            source.view.frame = CGRect(x:50,y:30,width:40,height:20)
            destination.view.frame = CGRect(x:180,y:30,width:80,height:40)
            root.addSubview(source.view)
            root.addSubview(destination.view)
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.02))
            precondition(nativeMatchedRegistry(window).pending.isEmpty)
            source.stopMatching()
            destination.stopMatching()
            source.removeLayers()
            destination.removeLayers()
            source.view.removeFromSuperview()
            destination.view.removeFromSuperview()
            precondition(!root.postsFrameChangedNotifications)
        }
        window.contentView = NSView(frame:.zero)
        window.close()
        print("MATCHED GEOMETRY REAL FRAME TIMER INTERRUPT DETACH ARC MEASURE NESTED REFRESH PASS")
    }
}
