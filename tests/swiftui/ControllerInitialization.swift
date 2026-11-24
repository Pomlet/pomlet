@testable import SwiftUI
import AppKit
@MainActor private final class InitializerController: NSViewController {
    static var calls = 0
    let initializedValue: Int
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        Self.calls += 1
        initializedValue = 37
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }
    required init?(coder: NSCoder) { nil }
}
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let controller = InitializerController()
        precondition(InitializerController.calls == 1 && controller.initializedValue == 37)
        print("NSViewController default construction invokes the Swift designated initializer: PASS")
    }
}
