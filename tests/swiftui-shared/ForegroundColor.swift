import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("FOREGROUND ENTER\n", stderr)
        fflush(stderr)
        let keyPath = \EnvironmentValues.foregroundColor
        var original = EnvironmentValues()
        precondition(original[keyPath: keyPath] == nil)
        let owned = Color(.sRGB, red: 0.12, green: 0.34, blue: 0.56, opacity: 1)
        original[keyPath: keyPath] = owned
        var copied = original
        original[keyPath: keyPath] = nil
        precondition(original.foregroundColor == nil && copied.foregroundColor == owned)
        copied[keyPath: keyPath] = .blue
        precondition(copied.foregroundColor == .blue && original.foregroundColor == nil)
        let retained = [copied, copied, copied]
        copied.foregroundColor = .red
        precondition(retained.allSatisfy { $0.foregroundColor == .blue })
        precondition(copied.foregroundColor == .red)
        fputs("PASS SDK foregroundColor default, property descriptor/keypath, owned optional Color and environment copy isolation\n", stderr)
        fflush(stderr)
    }
}
