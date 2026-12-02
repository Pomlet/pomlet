import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

final class Owner {
    var updates = 0
}
struct Child: NSViewControllerRepresentable {
    let owner: Owner
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: .zero)
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {
        owner.updates += 1
    }
}
func checkLayout() {
    precondition(MemoryLayout<_SafeAreaIgnoringLayout>.size == 1)
    precondition(MemoryLayout<_SafeAreaIgnoringLayout>.stride == 1)
    precondition(MemoryLayout<_SafeAreaIgnoringLayout>.alignment == 1)
    var modifier = _SafeAreaIgnoringLayout()
    precondition(modifier.edges == .all)
    modifier.edges = [.top, .trailing]
    precondition(modifier.edges.rawValue == 9)
    modifier.animatableData = EmptyAnimatableData()
    precondition(modifier.edges == [.top, .trailing])
    let copies = [modifier, modifier]
    precondition(copies[1].edges == [.top, .trailing])
    precondition(_SafeAreaIgnoringLayout.Body.self == Never.self)
    precondition(_SafeAreaIgnoringLayout.AnimatableData.self == EmptyAnimatableData.self)
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        checkLayout()
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let content = Child(owner: owner).edgesIgnoringSafeArea([.top, .trailing])
            let copies = [content, content]
            let host = NSHostingController(rootView: copies[1])
            host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 200)
            host.view.layoutSubtreeIfNeeded()
            precondition(owner.updates > 0, "selected edges preserve and mount the child")
            precondition(released === owner)
            host.rootView = copies[0]
            host.view.layoutSubtreeIfNeeded()
            precondition(released === owner, "root replacement retains the child")
        }
        precondition(released == nil, "safe area modifier releases its retained child")
        fputs("SAFE AREA IGNORING PASS\n", stderr)
    }
}
