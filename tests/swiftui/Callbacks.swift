@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_AppearanceActionModifier>.size == 4 * MemoryLayout<UnsafeRawPointer>.size)
        var appearances = 0
        var disappearances = 0
        var updatedDisappearances = 0
        func appeared() { appearances += 1 }
        func disappeared() { disappearances += 1 }
        var host: NSHostingController<ModifiedContent<Text, _AppearanceActionModifier>>? = NSHostingController(rootView: ModifiedContent(content: Text(verbatim: "Callbacks"), modifier: _AppearanceActionModifier(appear: appeared, disappear: disappeared)))
        let view = host!.view
        precondition(appearances == 0 && disappearances == 0)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        precondition(appearances == 1 && disappearances == 0)
        host!.rootView = ModifiedContent(content: Text(verbatim: "Updated callbacks"), modifier: _AppearanceActionModifier(appear: appeared, disappear: { updatedDisappearances += 1 }))
        precondition(appearances == 1)
        window.contentView = nil
        precondition(updatedDisappearances == 1 && disappearances == 0)
        window.contentView = view
        precondition(appearances == 2)
        host = nil
        precondition(updatedDisappearances == 2)
        window.contentView = nil
        precondition(updatedDisappearances == 2)
        var changes: [Int?] = []
        let changeHost = NSHostingController(rootView: Text(verbatim: "Changes").onChange(of: Optional<Int>.none) { changes.append($0) })
        _ = changeHost.view
        precondition(changes.isEmpty)
        changeHost.rootView = Text(verbatim: "Changes").onChange(of: Optional(3)) { changes.append($0) }
        precondition(changes == [3])
        changeHost.rootView = Text(verbatim: "Changes").onChange(of: Optional(3)) { changes.append($0) }
        precondition(changes == [3])
        changeHost.rootView = Text(verbatim: "Changes").onChange(of: Optional<Int>.none) { changes.append($0) }
        precondition(changes == [3, nil])
        print("Appearance attachment, callback replacement, cleanup and optional value changes: PASS")
    }
}
