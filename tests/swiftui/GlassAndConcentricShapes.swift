import SwiftUI
import AppKit

// Corner styles resolve to their fixed or minimum radius, concentric rectangles draw those corners, rounded
// rectangular shapes report their corners, glass and button sizing keep their content, and a window presents a
// SwiftUI view as a sheet whose root view can change.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func mount<Content: View>(_ content: Content) -> NSView {
    let host = NSHostingController(rootView: content)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    host.view.layoutSubtreeIfNeeded()
    return host.view
}

@MainActor private func texts(_ view: NSView) -> [String] { views(NSTextField.self, in: view).map(\.stringValue) }

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        let uneven = UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 6)
        precondition(ConcentricRectangle(corners: .fixed(6)).path(in: rect) == uneven.path(in: rect), "fixed corners")
        precondition(ConcentricRectangle(corners: .concentric(minimum: 6)).path(in: rect) == uneven.path(in: rect),
                     "concentric corners fall back to their minimum")
        precondition(ConcentricRectangle(corners: 6, isUniform: true).path(in: rect) == uneven.path(in: rect), "integer literal")
        precondition(ConcentricRectangle().path(in: rect) == Rectangle().path(in: rect), "concentric corners without a minimum are square")
        precondition(Edge.Corner.Style.concentric == .concentric(minimum: nil) && Edge.Corner.Style.fixed(2) != .concentric)

        var corners = RoundedRectangularShapeCorners(all: .fixed(3))
        corners[.bottomTrailing] = .fixed(9)
        precondition(corners.bottomTrailing == .fixed(9) && corners[.topLeading] == .fixed(3))
        precondition(RoundedRectangle(cornerRadius: 50).corners(in: CGSize(width: 40, height: 80)) == .fixed(20), "radius fits the size")
        precondition(RoundedRectangle(cornerRadius: 5).corners(in: nil) == .fixed(5))
        precondition(Rectangle().corners(in: nil) == .fixed(0))
        precondition(Capsule().corners(in: nil) == .fixed(.infinity))

        precondition(texts(mount(Text("contained").containerShape(RoundedRectangle(cornerRadius: 8)))) == ["contained"])
        precondition(texts(mount(ConcentricRectangle(corners: .fixed(4)).overlay(Text("shape")))).contains("shape"))

        precondition(Glass.regular != .clear && Glass.regular.tint(.red) != .regular && Glass.regular.interactive() != .regular)
        precondition(texts(mount(Text("glass").glassEffect())).contains("glass"))
        precondition(texts(mount(Text("tinted").glassEffect(.clear.tint(.blue), in: Circle()))).contains("tinted"))
        precondition(texts(mount(Text("plain").glassEffect(.identity, in: Rectangle()))).contains("plain"))
        precondition(texts(mount(GlassEffectContainer(spacing: 4) { Text("contained glass") })) == ["contained glass"])

        let glassButton = mount(Button("Press") {}.buttonStyle(GlassButtonStyle(.regular.interactive())).buttonSizing(.flexible))
        precondition(views(NSButton.self, in: glassButton).count == 1, "a glass button shows one button")
        precondition(ButtonSizing.flexible != .fitted && ButtonSizing.automatic == .automatic)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        var completed = false
        let sheet = window.beginSheet(content: { Text("first") }, completionHandler: { completed = true })
        guard let attached = window.attachedSheet, let content = attached.contentView else { preconditionFailure("the sheet is attached") }
        content.layoutSubtreeIfNeeded()
        precondition(texts(content) == ["first"], "the sheet shows its content")
        sheet.rootView = Text("second")
        content.layoutSubtreeIfNeeded()
        precondition(texts(content) == ["second"], "the sheet shows its new root view")
        window.endSheet(sheet)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        precondition(completed && window.attachedSheet == nil, "ending the sheet runs the completion handler")
        print("PASS")
    }
}
