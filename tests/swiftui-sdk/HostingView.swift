// NSHostingView hosts a root like NSHostingController: it reports the root's ideal size, follows
// rootView and sizingOptions updates and lays the content out in its bounds.
// Evidence: applications build NSHostingView(rootView:) and sets rootView through the class's dispatch thunks.
import AppKit
import SwiftUI
import Darwin

@MainActor
private func check(_ actual: CGSize, _ expected: CGSize, _ label: String) {
    guard actual == expected else {
        fputs("HOSTING VIEW FAIL \(label): \(actual), expected \(expected)\n", stderr)
        fflush(stderr)
        preconditionFailure(label)
    }
}

@main private struct HostingViewMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        let view = NSHostingView(rootView: Color.clear.frame(width: 80, height: 30))
        check(view.intrinsicContentSize, CGSize(width: 80, height: 30), "initial ideal")
        check(view.fittingSize, CGSize(width: 80, height: 30), "initial fitting")

        view.rootView = Color.clear.frame(width: 140, height: 60)
        check(view.intrinsicContentSize, CGSize(width: 140, height: 60), "updated ideal")

        view.sizingOptions = []
        check(view.intrinsicContentSize, CGSize(width: -1, height: -1), "disabled intrinsic")
        view.sizingOptions = .standardBounds
        check(view.intrinsicContentSize, CGSize(width: 140, height: 60), "restored ideal")

        view.safeAreaRegions = []
        view.frame = NSRect(x: 0, y: 0, width: 300, height: 200)
        view.layoutSubtreeIfNeeded()
        guard let content = view.subviews.first else { preconditionFailure("no hosted content") }
        check(content.frame.size, CGSize(width: 300, height: 200), "content fills bounds")

        print("NSHostingView hosts and updates its root: PASS")
    }
}
