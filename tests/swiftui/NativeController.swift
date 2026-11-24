@testable import SwiftUI
import AppKit

@MainActor private final class Lifecycle {
    var makeCount = 0
    var updateCount = 0
    var coordinatorCount = 0
    var lastValue = 0
    var dismantleCount = 0
}

private final class CanvasController: NSViewController {
    override func loadView() { view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10)) }
}

private struct NativeContent: NSViewControllerRepresentable {
    let lifecycle: Lifecycle
    let value: Int
    func makeCoordinator() -> Lifecycle {
        lifecycle.coordinatorCount += 1
        return lifecycle
    }
    func makeNSViewController(context: Context) -> CanvasController {
        precondition(context.coordinator === lifecycle)
        lifecycle.makeCount += 1
        return CanvasController()
    }
    func updateNSViewController(_ controller: CanvasController, context: Context) {
        precondition(context.coordinator === lifecycle)
        lifecycle.updateCount += 1
        lifecycle.lastValue = value
    }
    static func dismantleNSViewController(_ controller: CanvasController, coordinator: Lifecycle) {
        coordinator.dismantleCount += 1
    }
}

private struct CompositeContent: View {
    let lifecycle: Lifecycle
    let value: Int
    var body: Group<ZStack<TupleView<(EmptyView, _ConditionalContent<ModifiedContent<AnyView, _FlexFrameLayout>, EmptyView>)>>> {
        Group { ZStack {
            TupleView((EmptyView(), _ConditionalContent(storage: .trueContent(
                ModifiedContent(content: AnyView(NativeContent(lifecycle: lifecycle, value: value)), modifier: _FlexFrameLayout())
            ))))
        } }
    }
}

@main private struct ProbeMain {
    @MainActor static func main() {
        let lifecycle = Lifecycle()
        var host: NSHostingController<NativeContent>? = NSHostingController(rootView: NativeContent(lifecycle: lifecycle, value: 1))
        let view = host!.view
        precondition(host!.children.count == 1)
        precondition(view.subviews.count == 1)
        precondition(view.subviews[0].frame == view.bounds)
        precondition(lifecycle.makeCount == 1 && lifecycle.coordinatorCount == 1 && lifecycle.lastValue == 1)
        host!.rootView = NativeContent(lifecycle: lifecycle, value: 2)
        precondition(lifecycle.makeCount == 1 && lifecycle.updateCount == 2 && lifecycle.lastValue == 2)
        host = nil
        precondition(lifecycle.dismantleCount == 1)
        let erasedLifecycle = Lifecycle()
        let erasedHost = NSHostingController(rootView: AnyView(NativeContent(lifecycle: erasedLifecycle, value: 3)))
        precondition(erasedHost.view.subviews.count == 1 && erasedLifecycle.lastValue == 3)
        let compositeLifecycle = Lifecycle()
        let compositeHost = NSHostingController(rootView: CompositeContent(lifecycle: compositeLifecycle, value: 4))
        precondition(compositeHost.view.subviews.count == 1 && compositeLifecycle.lastValue == 4)
        compositeHost.rootView = CompositeContent(lifecycle: compositeLifecycle, value: 5)
        precondition(compositeLifecycle.makeCount == 1 && compositeLifecycle.lastValue == 5)
        let absentHost = NSHostingController(rootView: Group { Optional<NativeContent>.none })
        precondition(absentHost.view.subviews.isEmpty && absentHost.children.isEmpty)
        let optionalLifecycle = Lifecycle()
        let optionalHost = NSHostingController(rootView: Group {
            Optional.some(NativeContent(lifecycle: optionalLifecycle, value: 6))
        })
        _ = optionalHost.view
        precondition(optionalHost.children.count == 1 && optionalHost.view.subviews.count == 1)
        precondition(optionalLifecycle.makeCount == 1 && optionalLifecycle.lastValue == 6)
        optionalHost.rootView = Group { Optional<NativeContent>.none }
        precondition(optionalHost.view.subviews.isEmpty && optionalHost.children.isEmpty)
        precondition(optionalLifecycle.dismantleCount == 1)
        optionalHost.rootView = Group {
            Optional.some(NativeContent(lifecycle: optionalLifecycle, value: 7))
        }
        precondition(optionalHost.children.count == 1 && optionalHost.view.subviews.count == 1)
        precondition(optionalLifecycle.makeCount == 2 && optionalLifecycle.lastValue == 7)
        let geometryLifecycle = Lifecycle()
        var observedSizes: [CGSize] = []
        let geometry = GeometryReader { proxy in
            observedSizes.append(proxy.size)
            return NativeContent(lifecycle: geometryLifecycle, value: Int(proxy.size.width))
        }
        let geometryHost = NSHostingController(rootView: VStack { HStack { geometry } })
        let geometryView = geometryHost.view
        geometryView.frame = NSRect(x: 0, y: 0, width: 160, height: 80)
        precondition(observedSizes.last == geometryView.bounds.size)
        precondition(geometryLifecycle.makeCount == 1)
        func canvas(in controller: NSViewController) -> CanvasController? {
            if let result = controller as? CanvasController { return result }
            for child in controller.children {
                if let result = canvas(in: child) { return result }
            }
            return nil
        }
        let geometryCanvas = canvas(in: geometryHost)!
        precondition(geometryCanvas.view.bounds.size == geometryView.bounds.size)
        precondition(geometryLifecycle.lastValue == Int(geometryView.bounds.width))
        geometryView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        geometryHost.rootView = VStack { HStack { geometry } }
        precondition(observedSizes.last == geometryView.bounds.size)
        precondition(geometryLifecycle.makeCount == 1 && geometryLifecycle.lastValue == 800)
        precondition(canvas(in: geometryHost) === geometryCanvas)
        precondition(geometryCanvas.view.bounds.size == geometryView.bounds.size)
        print("Native controller creation, containment, update and dismantling: PASS")
    }
}
