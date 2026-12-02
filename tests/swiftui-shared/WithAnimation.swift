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
    let width: CGFloat
    let properties: MatchedGeometryProperties
    let anchor: UnitPoint
    @Namespace var namespace

    var body: some View {
        let source = fixed(Marker(recorder:recorder,source:true).matchedGeometryEffect(id:1,in:namespace),width:width,height:20)
        let destination = fixed(Marker(recorder:recorder,source:false).matchedGeometryEffect(id:1,in:namespace,properties:properties,anchor:anchor,isSource:false),width:80,height:40)
        return fixed(HStack(spacing:40) { TupleView((source,destination)) },width:240,height:120)
    }
}

private enum OwnedFailure: Error { case expected }

@main private struct WithAnimationProbe {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        var calls = 0
        withAnimation(nil) { calls += 1 }
        precondition(calls == 1, "withAnimation must execute its body exactly once")
        let result: (Int, String) = withAnimation(.linear(duration: 0.2)) { calls += 1; return (47, "owned result") }
        precondition(calls == 2 && result.0 == 47 && result.1 == "owned result", "generic result must survive")
        do {
            try withAnimation(.easeIn) { calls += 1; throw OwnedFailure.expected }
            preconditionFailure("body error must escape")
        } catch OwnedFailure.expected {}
        precondition(calls == 3)
        let nested = withAnimation(.easeOut) {
            withAnimation(nil) { calls += 1; return 91 }
        }
        precondition(nested == 91 && calls == 4)
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            let origin = Thread.current
            let value = withAnimation(.linear(duration: 0.1)) {
                precondition(!Thread.isMainThread && Thread.current === origin, "body stays on originating background thread")
                return withAnimation(nil) { 123 }
            }
            precondition(value == 123)
            semaphore.signal()
        }
        precondition(semaphore.wait(timeout: .now() + 5) == .success)
        print("WITH ANIMATION BODY RETURN THROW NESTED BACKGROUND PASS")
        fflush(nil)

        let recorder = Recorder()
        func scene(_ width: CGFloat) -> Scene {
            Scene(recorder: recorder, width: width, properties: .frame, anchor: .center)
        }
        let host = NSHostingController(rootView: scene(40))
        host.view.frame = CGRect(x: 0, y: 0, width: 240, height: 120)
        let window = NSWindow(contentRect: host.view.frame, styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host.view
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        func rect() -> CGRect { recorder.destination!.convert(recorder.destination!.bounds, to: host.view) }
        let initial = rect()
        precondition(initial == CGRect(x: 40, y: 50, width: 40, height: 20))
        withAnimation(.linear(duration: 0.2)) {
            host.rootView = scene(80)
            host.view.layoutSubtreeIfNeeded()
        }
        precondition(rect() == initial, "public animation scope must reach matched geometry")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.09))
        let middle = rect()
        precondition(middle.width > 40 && middle.width < 80, "real intermediate animated frame")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.16))
        precondition(rect() == CGRect(x: 20, y: 50, width: 80, height: 20))

        withAnimation(.linear(duration: 0.2)) {
            withAnimation(nil) {
                host.rootView = scene(40)
                host.view.layoutSubtreeIfNeeded()
            }
            precondition(rect() == initial, "nested nil scope must suppress animation")
            host.rootView = scene(80)
            host.view.layoutSubtreeIfNeeded()
        }
        precondition(rect() == initial, "outer animation restored after nested nil")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
        precondition(rect() == CGRect(x: 20, y: 50, width: 80, height: 20), "origin-thread async reset preserves pending animation")
        window.contentView = NSView(frame: .zero)
        window.close()
        print("WITH ANIMATION MATCHED PIXELS NESTED RESTORE ASYNC GUARD PASS")
    }
}
