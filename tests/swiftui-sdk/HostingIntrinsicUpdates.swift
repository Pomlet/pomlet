// A hosting controller's view invalidates its intrinsic content size when a new root view
// changes the ideal size, not when it keeps it (an animation frame that only changes a color), so that
// windows are not laid out again for every frame.
import AppKit
import ObjectiveC
import SwiftUI
import Darwin

nonisolated(unsafe) private var invalidations: [ObjectIdentifier: Int] = [:]

extension NSView {
    @objc func countingInvalidateIntrinsicContentSize() {
        invalidations[ObjectIdentifier(self), default: 0] += 1
        countingInvalidateIntrinsicContentSize()
    }
}

@MainActor
private func check(_ condition: Bool, _ label: String) {
    guard condition else {
        fputs("HOSTING INTRINSIC UPDATES FAIL \(label)\n", stderr)
        fflush(stderr)
        exit(1)
    }
}

private struct Box: View {
    let width: CGFloat
    let color: Color
    var body: some View { color.frame(width: width, height: 20) }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let original = class_getInstanceMethod(NSView.self, #selector(NSView.invalidateIntrinsicContentSize))!
        let counting = class_getInstanceMethod(NSView.self, #selector(NSView.countingInvalidateIntrinsicContentSize))!
        method_exchangeImplementations(original, counting)

        let controller = NSHostingController(rootView: Box(width: 40, color: .red))
        let view = controller.view
        let count = { invalidations[ObjectIdentifier(view)] ?? 0 }
        check(view.intrinsicContentSize == NSSize(width: 40, height: 20), "initial size \(view.intrinsicContentSize)")

        var before = count()
        for color in [Color.blue, .red, .blue] { controller.rootView = Box(width: 40, color: color) }
        check(count() == before, "same size invalidated \(count() - before) times")

        controller.rootView = Box(width: 60, color: .red)
        check(count() > before, "a new size was not invalidated")
        check(view.intrinsicContentSize == NSSize(width: 60, height: 20), "new size \(view.intrinsicContentSize)")

        before = count()
        controller.rootView = Box(width: 70, color: .red)
        controller.rootView = Box(width: 80, color: .red)
        check(count() > before, "changed sizes were not invalidated")
        check(view.intrinsicContentSize == NSSize(width: 80, height: 20), "latest size \(view.intrinsicContentSize)")

        print("PASS")
    }
}
