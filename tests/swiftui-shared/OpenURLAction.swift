import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private final class Lifetime {}
private final class Counts {
    var made = 0
    var updated = 0
    var accepted: [Bool] = []
    weak var view: NSView?
}
private struct Reader: NSViewRepresentable {
    let counts: Counts
    let url: URL
    func makeNSView(context: Context) -> NSView {
        counts.made += 1
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        counts.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        counts.updated += 1
        context.environment.openURL(url) { counts.accepted.append($0) }
    }
}

private struct SizedReader: NSViewRepresentable {
    let counts: Counts
    let height: CGFloat
    func makeNSView(context: Context) -> NSView {
        counts.made += 1
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 90, height: height))
        counts.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { counts.updated += 1 }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 90, height: height)
    }
}

@main private struct Main {
    @MainActor static func main() {
        fputs("OPENURL ENTER\n", stderr)
        fflush(stderr)
        let url = URL(string: "https://example.invalid/pomlet-test")!
        let replacement = URL(string: "https://example.invalid/replacement")!
        var events: [String] = []
        for (result, accepted) in [(OpenURLAction.Result.handled, true), (.discarded, false)] {
            let action = OpenURLAction { received in
                precondition(received == url)
                events.append("handler")
                return result
            }
            events.append("before")
            action(url) { value in
                precondition(value == accepted && Thread.isMainThread)
                events.append("completion")
            }
            events.append("after")
        }
        precondition(events == ["before", "handler", "completion", "after", "before", "handler", "completion", "after"])
        var fireCount = 0
        OpenURLAction { received in precondition(received == url); fireCount += 1; return .handled }(url)
        precondition(fireCount == 1)
        // Construct system dispositions without performing external navigation.
        _ = OpenURLAction.Result.systemAction
        _ = OpenURLAction.Result.systemAction(replacement)

        weak var lifetime: Lifetime?
        var stored: OpenURLAction?
        do {
            let capture = Lifetime()
            lifetime = capture
            stored = OpenURLAction { [capture] _ in _ = capture; return .handled }
        }
        precondition(lifetime != nil)
        var environment = EnvironmentValues()
        environment.font = .title
        environment.openURL = stored!
        stored = nil
        environment.font = .body
        var copied: EnvironmentValues? = environment
        var accepted: Bool?
        copied!.openURL(url) { accepted = $0 }
        precondition(accepted == true && environment.font == .body && lifetime != nil)
        environment.openURL = OpenURLAction { _ in .discarded }
        precondition(lifetime != nil)
        copied = nil
        environment.openURL(url) { accepted = $0 }
        precondition(accepted == false)
        environment = EnvironmentValues()
        precondition(lifetime == nil)

        _ = NSApplication.shared
        let counts = Counts()
        func content(_ handler: OpenURLAction) -> some View {
            Reader(counts: counts, url: url)
                .foregroundStyle(Color.blue)
                .environment(\.openURL, handler)
                .environment(\.isEnabled, false)
                .foregroundStyle(Color.red)
        }
        let handled = OpenURLAction { received in precondition(received == url); return .handled }
        let discarded = OpenURLAction { received in precondition(received == url); return .discarded }
        let host = NSHostingController(rootView: content(handled))
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
        host.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        let child = counts.view!
        precondition(counts.made == 1 && !counts.accepted.isEmpty && counts.accepted.allSatisfy { $0 })
        let before = counts.accepted.count
        host.rootView = content(discarded)
        host.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        precondition(counts.view === child && counts.made == 1 && counts.accepted.count > before)
        precondition(counts.accepted.dropFirst(before).allSatisfy { !$0 })
        let measured = Counts()
        func sized(_ height: CGFloat, _ font: Font) -> some View {
            SizedReader(counts: measured, height: height)
                .environment(\.font, font)
                .environment(\.openURL, handled)
                .frame(width: 200)
        }
        let sizedHost = NSHostingController(rootView: sized(17, .title))
        sizedHost.view.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
        sizedHost.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        let measuredView = measured.view!
        precondition(measured.made == 1 && measuredView.frame.size == CGSize(width: 200, height: 17))
        sizedHost.rootView = sized(29, .body)
        sizedHost.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        precondition(measured.made == 1 && measured.view === measuredView)
        precondition(measuredView.frame.size == CGSize(width: 200, height: 29))
        fputs("PASS OpenURLAction synchronous custom results/completion, captured ARC, environment copy and nested mounted propagation\n", stderr)
        fflush(stderr)
    }
}
