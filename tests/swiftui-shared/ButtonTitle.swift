import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private struct RoleProbeStyle: PrimitiveButtonStyle {
    let inspect: (ButtonRole?) -> Void
    @MainActor func makeBody(configuration: Configuration) -> some View {
        inspect(configuration.role)
        return Button(action: configuration.trigger) { configuration.label }
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var clicks = 0
        var roles: [ButtonRole?] = []
        func buttons(_ view: NSView) -> [NSButton] {
            (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(buttons)
        }
        func labels(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(labels)
        }
        func content(_ title: String, role: ButtonRole?, action: @escaping () -> Void) -> some View {
            Button(title, role: role, action: action)
                .buttonStyle(RoleProbeStyle(inspect: { roles.append($0) }))
        }
        let first = content("Cancel", role: .cancel, action: { clicks += 1 })
        let copies = [first, first]
        let host = NSHostingController(rootView: copies[1])
        let initial = buttons(host.view).first!
        precondition(labels(initial).contains { $0.stringValue == "Cancel" } && roles.last! == .cancel)
        initial.performClick(nil)
        precondition(clicks == 1)
        host.rootView = content("Continue", role: nil, action: { clicks += 10 })
        precondition(buttons(host.view).first === initial && labels(initial).contains { $0.stringValue == "Continue" } && roles.last! == nil)
        initial.performClick(nil)
        precondition(clicks == 11)

        let substring = "Substring".dropFirst(3)
        let ordinary = Button(substring, action: { clicks += 100 })
        let ordinaryCopies = [ordinary, ordinary]
        let plainHost = NSHostingController(rootView: ordinaryCopies[0])
        let plain = buttons(plainHost.view).first!
        precondition(labels(plain).contains { $0.stringValue == "string" })
        plain.performClick(nil)
        precondition(clicks == 111)
        let genericRole = Button(role: .destructive, action: { clicks += 1000 }) { Text(verbatim: "Generic role") }
        let genericHost = NSHostingController(rootView: genericRole.buttonStyle(RoleProbeStyle(inspect: { roles.append($0) })))
        buttons(genericHost.view).first!.performClick(nil)
        precondition(clicks == 1111 && roles.last! == .destructive)
        fputs("Button StringProtocol title/role constructors, owned copies, native labels/actions/identity and primitive role propagation: PASS\n", stderr)
        fflush(stderr)
    }
}
