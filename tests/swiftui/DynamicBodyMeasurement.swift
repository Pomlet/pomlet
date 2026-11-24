@testable import SwiftUI
import AppKit

private final class BodyRecorder {
    var size = CGSize(width: 28, height: 15)
    var dates: [Date] = []
    var namespaces: [(Namespace.ID, Namespace.ID)] = []
}

private struct NamespaceBody: View {
    let recorder: BodyRecorder
    let size: CGSize
    @Namespace var namespace

    var body: some View {
        recorder.namespaces.append((namespace, namespace))
        return Rectangle().frame(width: size.width, height: size.height)
    }
}

@MainActor private func shapeLeaf(_ root: NSView) -> NativeShapeView? {
    if let shape = root as? NativeShapeView { return shape }
    return root.subviews.lazy.compactMap(shapeLeaf).first
}

// Native macOS 26.3.1 SDK oracle measures the current body at 28x15,
// then 46x21 after a real Timeline tick or Namespace root-value update.
@main private struct DynamicBodyMeasurement {
    @MainActor static func main() {
        _ = NSApplication.shared
        let proposals = [ProposedViewSize(width: nil, height: nil),
            ProposedViewSize(width: 0, height: 0), ProposedViewSize(width: 120, height: 60)]
        let recorder = BodyRecorder()
        let timeline = TimelineView(AnimationTimelineSchedule(minimumInterval: 0.04)) { context in
            recorder.dates.append(context.date)
            return Rectangle().frame(width: recorder.size.width, height: recorder.size.height)
        }
        guard let native = nativeControllerContent(timeline, bounds: .zero) else { fatalError("timeline mount") }
        let mount = HostedControllerMount(native)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 60),
            styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = mount.controller.view
        for proposal in proposals { precondition(mount.measure(proposal) == recorder.size) }
        precondition(shapeLeaf(mount.controller.view)?.bounds.size == recorder.size)
        recorder.size = CGSize(width: 46, height: 21)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.20))
        precondition(recorder.dates.count >= 3 && recorder.dates.last! > recorder.dates.first!)
        for proposal in proposals { precondition(mount.measure(proposal) == recorder.size) }
        precondition(shapeLeaf(mount.controller.view)?.bounds.size == recorder.size)
        window.contentView = NSView(frame: .zero)
        let detachedCount = recorder.dates.count
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        precondition(recorder.dates.count == detachedCount)
        mount.dismantle()
        window.close()

        let paused = BodyRecorder()
        let pausedTimeline = TimelineView(AnimationTimelineSchedule(paused: true)) { context in
            paused.dates.append(context.date)
            return Rectangle().frame(width: paused.size.width, height: paused.size.height)
        }
        guard let pausedNative = nativeControllerContent(pausedTimeline, bounds: .zero) else { fatalError("paused mount") }
        let pausedMount = HostedControllerMount(pausedNative)
        let pausedWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 60),
            styleMask: [], backing: .buffered, defer: false)
        pausedWindow.isReleasedWhenClosed = false
        pausedWindow.contentView = pausedMount.controller.view
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        for proposal in proposals { precondition(pausedMount.measure(proposal) == paused.size) }
        precondition(paused.dates.count == 1)
        pausedMount.dismantle()
        pausedWindow.contentView = NSView(frame: .zero)
        pausedWindow.close()

        let value = NamespaceBody(recorder: recorder, size: CGSize(width: 28, height: 15))
        let offsets = nativeNamespaceFields(NamespaceBody.self)
        precondition(offsets.count == 1)
        let namespaceMount = HostedControllerMount(NativeNamespaceContent(value: value, offsets: offsets))
        let namespaceWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 60),
            styleMask: [], backing: .buffered, defer: false)
        namespaceWindow.isReleasedWhenClosed = false
        namespaceWindow.contentView = namespaceMount.controller.view
        for proposal in proposals { precondition(namespaceMount.measure(proposal) == value.size) }
        let first = recorder.namespaces.last!
        precondition(first.0 == first.1)
        let replacement = NamespaceBody(recorder: recorder, size: CGSize(width: 46, height: 21))
        namespaceMount.update(NativeNamespaceContent(value: replacement, offsets: offsets))
        for proposal in proposals { precondition(namespaceMount.measure(proposal) == replacement.size) }
        precondition(shapeLeaf(namespaceMount.controller.view)?.bounds.size == replacement.size)
        precondition(recorder.namespaces.allSatisfy { $0.0 == first.0 && $0.1 == first.1 })
        namespaceMount.dismantle()
        precondition(namespaceMount.measure(ProposedViewSize(width: nil, height: nil)) == nil)
        namespaceMount.update(NativeNamespaceContent(value: replacement, offsets: offsets))
        precondition(recorder.namespaces.last!.0 != first.0)
        namespaceMount.dismantle()
        namespaceWindow.contentView = NSView(frame: .zero)
        namespaceWindow.close()

        weak var released: BodyRecorder?
        autoreleasepool {
            let owner = BodyRecorder()
            released = owner
            let owned = TimelineView(AnimationTimelineSchedule(paused: true)) { [owner] _ in
                Rectangle().frame(width: owner.size.width, height: owner.size.height)
            }
            guard let native = nativeControllerContent(owned, bounds: .zero) else { fatalError("owned timeline") }
            let mount = HostedControllerMount(native)
            precondition(mount.measure(ProposedViewSize(width: nil, height: nil)) == owner.size)
            mount.dismantle()
        }
        precondition(released == nil)
        autoreleasepool {
            let owner = BodyRecorder()
            released = owner
            let value = NamespaceBody(recorder: owner, size: owner.size)
            let mount = HostedControllerMount(NativeNamespaceContent(value: value, offsets: offsets))
            precondition(mount.measure(ProposedViewSize(width: nil, height: nil)) == owner.size)
            mount.dismantle()
        }
        precondition(released == nil)
        print("DYNAMIC BODY MEASUREMENT TIMELINE TICKS PAUSED DETACH NAMESPACE UPDATE ID ARC PASS")
    }
}
