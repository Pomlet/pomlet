@testable import SwiftUI
import AppKit

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        var firstCount = 0
        var secondCount = 0
        let host = NSHostingController(rootView: Button(action: { firstCount += 1 }, label: { EmptyView() }))
        precondition(firstCount == 0)
        let container = host.view
        precondition(host.children.count == 1)
        let button = container.subviews[0] as! NSButton
        button.performClick(nil)
        precondition(firstCount == 1)
        host.rootView = Button(action: { secondCount += 1 }, label: { EmptyView() })
        precondition(host.children.count == 1 && container.subviews[0] === button)
        button.performClick(nil)
        precondition(firstCount == 1 && secondCount == 1)
        print("Native button action dispatch and root updates: PASS")
    }
}
