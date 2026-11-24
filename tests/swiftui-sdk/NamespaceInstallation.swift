import SwiftUI
import AppKit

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
        print("NAMESPACE MOUNT FIELD IDENTITY UPDATE COPY PASS")
    }
}
