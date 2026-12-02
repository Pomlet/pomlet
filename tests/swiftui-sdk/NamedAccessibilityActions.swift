import AppKit
import SwiftUI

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
        var builders = 0
        weak var originalOwner: Owner?
        weak var updatedOwner: Owner?
        autoreleasepool {
            let counts = Counts()
            let baseline = NSAccessibilityCustomAction(name: "Baseline") { true }
            func content(_ height: CGFloat, names: [String]) -> some View {
                let owner = Owner()
                if height == 17 { originalOwner = owner }
                else { updatedOwner = owner }
                return Child(counts: counts, height: height, baseline: baseline).accessibilityActions {
                    let _ = { builders += 1 }()
                    ForEach(names, id: \.self) { [owner] name in
                        Text(verbatim: name).accessibilityAction(named: name) { [owner] in owner.calls.append(name) }
                    }
                }.frame(width: 200)
            }
            let original = content(17, names: ["First", "Second"])
            precondition(builders == 1 && originalOwner != nil)
            let copies = [original, original]
            precondition(builders == 1)
            let first: ModifiedContent<Text, AccessibilityAttachmentModifier> = Text(verbatim: "Source row")
                .accessibilityAction(named: String("String action")) { [owner = originalOwner!] in owner.calls.append("string") }
            let second: ModifiedContent<Text, AccessibilityAttachmentModifier> = first
                .accessibilityAction(named: Text(verbatim: "Text action")) { [owner = originalOwner!] in owner.calls.append("text") }
            let key: LocalizedStringKey = "Key action"
            let third: ModifiedContent<Text, AccessibilityAttachmentModifier> = second
                .accessibilityAction(named: key) { [owner = originalOwner!] in owner.calls.append("key") }
            let namedCopies = [first, second, third]
            precondition(namedCopies.count == 3 && AccessibilityAttachmentModifier.Body.self == Never.self)
            let host = NSHostingController(rootView: copies[1])
            host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            let child = counts.view!
            precondition(counts.made == 1 && child.frame.size == CGSize(width: 200, height: 17))
            precondition(child.subviews.isEmpty && originalOwner!.calls.isEmpty && builders == 1)
            #if POMLET_DARLING
            precondition(child.accessibilityCustomActions()!.map { $0.name } == ["Baseline", "First", "Second"])
            precondition(child.accessibilityCustomActions()![1].handler!())
            precondition(originalOwner!.calls == ["First"])
            #endif
            host.rootView = copies[0]
            host.view.layoutSubtreeIfNeeded()
            precondition(builders == 1 && counts.view === child && counts.made == 1)
            host.rootView = content(29, names: ["Updated"])
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            precondition(builders == 2 && counts.made == 1 && counts.view === child)
            precondition(child.frame.size == CGSize(width: 200, height: 29) && child.subviews.isEmpty)
            precondition(originalOwner != nil && updatedOwner != nil && updatedOwner!.calls.isEmpty)
            #if POMLET_DARLING
            precondition(child.accessibilityCustomActions()!.map { $0.name } == ["Baseline", "Updated"])
            precondition(child.accessibilityCustomActions()![1].handler!())
            precondition(updatedOwner!.calls == ["Updated"] && originalOwner!.calls == ["First"])
            #else
            precondition(originalOwner!.calls.isEmpty)
            #endif
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(originalOwner == nil && updatedOwner == nil && builders == 2)
        fputs("Named actions SDK overload metadata, Word ForEach, builder timing, child measurement/identity and ARC: PASS\n", stderr)
        fflush(stderr)
    }
}
