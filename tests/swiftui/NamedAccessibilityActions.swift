@testable import SwiftUI
import AppKit
private final class Owner { var calls: [String] = [] }
private final class Counts { var made = 0; weak var view: NSView? }
private struct Child: NSViewRepresentable {
    let counts: Counts
    let height: CGFloat
    let baseline: NSAccessibilityCustomAction
    func makeNSView(context: Context) -> NSView {
        counts.made += 1
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 90, height: height))
        view.setAccessibilityCustomActions([baseline])
        counts.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 90, height: height)
    }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var released: Owner?
        autoreleasepool {
            let baseline = NSAccessibilityCustomAction(name: "Baseline") { true }
            let counts = Counts()
            let owner = Owner()
            released = owner
            let first = Text(verbatim: "Source row").accessibilityAction(named: String("Same")) { [owner] in owner.calls.append("old") }
            let second = first.accessibilityAction(named: Text(verbatim: "Text")) { [owner] in owner.calls.append("text") }
                .accessibilityAction(named: LocalizedStringKey("Key")) { [owner] in owner.calls.append("key") }
                .accessibilityAction(named: String("Same")) { [owner] in owner.calls.append("new") }
            let copies = [first, second]
            let extracted = copies[0].nativeAccessibilityActions()
            assert(extracted.map { $0.name } == ["Same", "Key", "Text", "Same"])
            extracted.forEach { assert($0.handler!()) }
            assert(owner.calls == ["new", "key", "text", "old"])
            owner.calls.removeAll()
            func content(_ height: CGFloat, names: [String]) -> some View {
                Child(counts: counts, height: height, baseline: baseline).accessibilityActions {
                    ForEach(names, id: \.self) { [owner] name in
                        Text(verbatim: name).accessibilityAction(named: name) { [owner] in owner.calls.append(name) }
                    }
                }.frame(width: 200)
            }
            let host = NSHostingController(rootView: content(17, names: ["First", "Second"]))
            host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
            host.view.layoutSubtreeIfNeeded()
            let child = counts.view!
            assert(counts.made == 1 && child.frame.size == CGSize(width: 200, height: 17))
            assert(child.subviews.isEmpty)
            assert(child.accessibilityCustomActions()!.map { $0.name } == ["Baseline", "First", "Second"])
            assert(owner.calls.isEmpty)
            assert(child.accessibilityCustomActions()![1].handler!())
            assert(owner.calls == ["First"])
            host.rootView = content(29, names: ["Updated"])
            host.view.layoutSubtreeIfNeeded()
            assert(counts.made == 1 && counts.view === child && child.frame.size == CGSize(width: 200, height: 29))
            assert(child.accessibilityCustomActions()!.map { $0.name } == ["Baseline", "Updated"])
            assert(child.accessibilityCustomActions()![1].handler!())
            assert(owner.calls == ["First", "Updated"])
            let standalone = NSHostingController(rootView: Child(counts: Counts(), height: 17, baseline: baseline)
                .accessibilityAction(named: String("Standalone")) { [owner] in owner.calls.append("standalone") }.frame(width: 200))
            standalone.view.layoutSubtreeIfNeeded()
            @MainActor func find(_ view: NSView) -> NSView? {
                if view.accessibilityCustomActions()?.last?.name == "Standalone" { return view }
                return view.subviews.lazy.compactMap(find).first
            }
            assert(find(standalone.view)!.accessibilityCustomActions()!.last!.handler!())
            assert(owner.calls.last == "standalone")
        }
        assert(released == nil)
        fputs("Named accessibility owned PASS shared prepend duplicates Word ForEach callbacks update measurement standalone ARC\n", stderr)
    }
}
