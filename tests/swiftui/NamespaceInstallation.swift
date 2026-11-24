@testable import SwiftUI
import AppKit

final class ScopeRecorder { var colors: [Color?] = [] }
struct ScopedNamespaceView: View {
    let record: () -> Void
    @Namespace var namespace
    var body: Text {
        record()
        _ = namespace
        return Text(verbatim: "scoped")
    }
}

final class Recorder {
    var samples: [(Namespace.ID, Namespace.ID, Namespace.ID)] = []
}
struct NamespaceView: View {
    let recorder: Recorder
    var version: Int
    @Namespace var first
    @Namespace var second

    var body: Text {
        let initial = first
        recorder.samples.append((initial, first, second))
        return Text(verbatim: "namespace \(version)")
    }
}
@main struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let wrapper = Namespace()
        let copy = wrapper
        precondition(wrapper.wrappedValue != wrapper.wrappedValue)
        precondition(copy.wrappedValue != wrapper.wrappedValue)
        precondition(MemoryLayout<Namespace>.size == 8)
        precondition(MemoryLayout<Namespace.ID>.size == 8)

        let recorder = Recorder()
        let original = NamespaceView(recorder: recorder,version: 0)
        let host = NSHostingController(rootView: original)
        _ = host.view
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
        precondition(!recorder.samples.isEmpty)
        let first = recorder.samples.last!
        precondition(first.0 == first.1)
        precondition(first.0 != first.2)
        precondition(original.first != original.first)
        host.rootView = NamespaceView(recorder: recorder,version: 1)
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
        let updated = recorder.samples.last!
        precondition(updated.0 == first.0 && updated.2 == first.2)
        precondition(recorder.samples.allSatisfy { $0.0 == $0.1 && $0.0 != $0.2 })
        let offsets = nativeNamespaceFields(NamespaceView.self)
        precondition(offsets.count == 2)
        let isolated = Recorder()
        let controller = NativeNamespaceController<NamespaceView>()
        controller.updateNamespaceView(NamespaceView(recorder:isolated,version:0), offsets:offsets)
        let installed = isolated.samples.last!
        controller.updateNamespaceView(NamespaceView(recorder:isolated,version:1), offsets:offsets)
        precondition(isolated.samples.last!.0 == installed.0)
        controller.stopNamespaces()
        controller.updateNamespaceView(NamespaceView(recorder:isolated,version:2), offsets:offsets)
        precondition(isolated.samples.last!.0 != installed.0)
        controller.stopNamespaces()
        weak var released: Recorder?
        autoreleasepool {
            var ownedHost: NSHostingController<NamespaceView>?
            do {
                let owner = Recorder()
                released = owner
                ownedHost = NSHostingController(rootView:NamespaceView(recorder:owner,version:0))
                _ = ownedHost!.view
            }
            precondition(released != nil)
            ownedHost = nil
        }
        precondition(released == nil)
        let scopedRecorder = ScopeRecorder()
        let scopedValue = ScopedNamespaceView { scopedRecorder.colors.append(NativeEnvironmentScope.current.foregroundColor) }
        let scopedOffsets = nativeNamespaceFields(ScopedNamespaceView.self)
        var redEnvironment = EnvironmentValues()
        redEnvironment.foregroundColor = .red
        let mount = NativeEnvironmentScope.withValue(redEnvironment) {
            HostedControllerMount(NativeNamespaceContent(value:scopedValue,offsets:scopedOffsets))
        }
        let scopedController = mount.controller as! NativeNamespaceController<ScopedNamespaceView>
        scopedController.updateNamespaceView(scopedValue,offsets:scopedOffsets)
        precondition(scopedRecorder.colors.count == 2)
        precondition(scopedRecorder.colors.allSatisfy { $0 == .red })
        var blueEnvironment = EnvironmentValues()
        blueEnvironment.foregroundColor = .blue
        NativeEnvironmentScope.withValue(blueEnvironment) {
            mount.update(NativeNamespaceContent(value:scopedValue,offsets:scopedOffsets))
        }
        scopedController.updateNamespaceView(scopedValue,offsets:scopedOffsets)
        precondition(scopedRecorder.colors.suffix(2).allSatisfy { $0 == .blue })
        mount.dismantle()
        print("NAMESPACE MOUNT FIELD IDENTITY UPDATE COPY DISMANTLE ARC SCOPE PASS")
    }
}
