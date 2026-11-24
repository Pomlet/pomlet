import Foundation
import AppKit
import SwiftUI

private final class Capture { var calls = 0 }

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        _ = Text(verbatim: "actor regression")
        fputs("MAIN ACTOR ENTER\n", stderr)
        fflush(stderr)
        let actor = MainActor.shared
        precondition(actor === MainActor.shared)
        precondition(type(of: actor) == MainActor.self)
        weak var weakCapture: Capture?
        var callback: (() -> MainActor)?
        do {
            let capture = Capture()
            weakCapture = capture
            callback = { [actor, capture] in
                capture.calls += 1
                return actor
            }
            precondition(callback!() === actor && capture.calls == 1)
        }
        precondition(weakCapture != nil)
        callback = nil
        precondition(weakCapture == nil)
        fputs("PASS SDK real MainActor singleton identity/type and captured closure cleanup\n", stderr)
        fflush(stderr)
    }
}
