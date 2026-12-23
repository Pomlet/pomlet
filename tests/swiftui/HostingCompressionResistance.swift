import SwiftUI
import AppKit

// Covers a quirk: hosting views resist compression of their ideal size only at low priority, so a large
// ideal size inside a scroll view does not grow the window (see resistHostedCompressionWeakly).

private struct Large: View {
    var body: some View {
        Color.blue.frame(idealWidth: 1064, idealHeight: 810)
    }
}

@MainActor private func expectLowCompressionResistance(_ name: String, _ view: NSView) {
    let horizontal = view.contentCompressionResistancePriority(for: .horizontal)
    let vertical = view.contentCompressionResistancePriority(for: .vertical)
    precondition(horizontal == .defaultLow && vertical == .defaultLow, "\(name) resists compression at \(horizontal.rawValue)/\(vertical.rawValue)")
    let size = view.intrinsicContentSize
    precondition(size.width == 1064 && size.height == 810, "\(name) intrinsic size \(size)")
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        expectLowCompressionResistance("NSHostingView", NSHostingView(rootView: Large()))

        let controller = NSHostingController(rootView: Large())
        let hosted = controller.view
        expectLowCompressionResistance("NSHostingController.view", hosted)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 672),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        let scroll = NSScrollView(frame: window.contentView!.bounds)
        scroll.autoresizingMask = [.width, .height]
        let document = NSView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        window.contentView!.addSubview(scroll)
        hosted.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(hosted)
        let clip = scroll.contentView
        NSLayoutConstraint.activate([
            hosted.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            hosted.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            hosted.topAnchor.constraint(equalTo: document.topAnchor),
            hosted.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            document.topAnchor.constraint(equalTo: clip.topAnchor),
            document.widthAnchor.constraint(equalTo: clip.widthAnchor),
            document.heightAnchor.constraint(equalTo: clip.heightAnchor),
        ])
        let before = window.frame
        window.layoutIfNeeded()
        precondition(window.frame.size == before.size, "window grew from \(before.size) to \(window.frame.size)")
        print("HOSTING COMPRESSION RESISTANCE OK \(window.frame.size)")
        withExtendedLifetime(controller) {}
    }
}
