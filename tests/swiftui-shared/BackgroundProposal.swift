import SwiftUI
import AppKit

@MainActor private final class Record {
    weak var view: NSView?
    var proposals: [CGSize] = []
}

private struct ProposalView: NSViewRepresentable {
    let record: Record

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        record.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        let size = CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
        record.proposals.append(size)
        return size
    }
}

@MainActor private func check<Background: View>(_ background: Background, record: Record,
                                               size: CGSize, label: String) {
    let host = NSHostingController(rootView: Text(verbatim: "Button").frame(width: size.width, height: size.height)
        .background(background))
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                          styleMask: [], backing: .buffered, defer: false)
    window.contentView = host.view
    host.view.setFrameSize(size)
    window.layoutIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    host.view.layoutSubtreeIfNeeded()
    precondition(record.proposals.contains(size), "\(label): background did not receive primary size \(size)")
    precondition(record.view?.frame.size == size, "\(label): background frame \(String(describing: record.view?.frame))")
    precondition(!window.isVisible)
    window.contentView = nil
    print("PASS \(label) background proposal and frame \(size.width)x\(size.height)")
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for size in [CGSize(width: 120, height: 30), CGSize(width: 180, height: 45)] {
            let direct = Record()
            check(ProposalView(record: direct).clipped(), record: direct, size: size, label: "wrapped representable")
            let shape = Record()
            check(RoundedRectangle(cornerRadius: 4).fill(Color.blue)
                .overlay(ProposalView(record: shape)).clipped(), record: shape, size: size, label: "wrapped shape")
        }
    }
}
