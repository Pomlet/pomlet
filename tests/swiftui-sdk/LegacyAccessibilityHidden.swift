import SwiftUI
import AppKit

final class HiddenOwner { var calls = 0 }

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("LEGACY ACCESSIBILITY HIDDEN ENTER\n",stderr)
        weak var released: HiddenOwner?
        autoreleasepool {
            func makeImage() -> ModifiedContent<Image,AccessibilityAttachmentModifier> {
                let owner = HiddenOwner()
                released = owner
                return Image(systemName: "star")
                    .resizable(capInsets: EdgeInsets(top: 1,leading: 2,bottom: 3,trailing: 4),resizingMode: .stretch)
                    .accessibility(hidden: true)
                    .accessibilityScrollAction { [owner] _ in owner.calls += 1 }
            }
            let hidden = makeImage()
            precondition(released != nil,"attachment retains callback owner after factory returns")
            let visible: ModifiedContent<Image,AccessibilityAttachmentModifier> = hidden.accessibility(hidden: false)
            let copies = [hidden,visible]
            // Match the SDK-inlined payload applications use, independently of padding conveniences.
            let padded = ModifiedContent(content: copies[1],modifier: _PaddingLayout(edges: .all,insets: EdgeInsets(top: 4,leading: 4,bottom: 4,trailing: 4)))
            let host = NSHostingController(rootView: padded)
            let native = host.view
            native.layoutSubtreeIfNeeded()
            host.rootView = ModifiedContent(content: copies[0],modifier: _PaddingLayout(edges: .all,insets: EdgeInsets(top: 7,leading: 7,bottom: 7,trailing: 7)))
            native.layoutSubtreeIfNeeded()
            precondition(host.view === native)
            precondition(released!.calls == 0,"mount does not fabricate accessibility events")
            fputs("LEGACY ACCESSIBILITY HIDDEN MOUNT PASS\n",stderr)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil,"copied accessibility attachment cleanup")
        fputs("LEGACY ACCESSIBILITY HIDDEN PASS\n",stderr)
        fflush(stderr)
    }
}
