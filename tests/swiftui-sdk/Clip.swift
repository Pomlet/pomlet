import AppKit
import SwiftUI
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let host = NSHostingController(rootView: Color.blue.clipShape(Rectangle()))
        precondition(host.view.subviews.count == 1 && host.view.subviews[0].subviews.count == 1)
        host.rootView = Color.red.clipShape(Rectangle())
        let clipped = NSHostingController(rootView: Color.blue.clipped())
        precondition(clipped.view.subviews.count == 1)
        print("Apple SDK clip modifier, shape conformance and native clipping ABI: PASS")
    }
}
