@testable import SwiftUI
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
            precondition(copies[0].modifier.hidden == true && copies[1].modifier.hidden == false)
            let action = copies[1].modifier.scrollAction
            precondition(action != nil,"legacy overload preserves other attachment storage")
            action?(.top)
            precondition(released!.calls == 1)
            // Match the SDK's inlined padding payload without adding a new API.
            let padded = ModifiedContent(content: copies[1],modifier: _PaddingLayout(edges: .all,insets: EdgeInsets(_all: 4)))
            let host = NSHostingController(rootView: padded)
            let native = host.view
            native.layoutSubtreeIfNeeded()
            host.rootView = ModifiedContent(content: copies[0],modifier: _PaddingLayout(edges: .all,insets: EdgeInsets(_all: 7)))
            native.layoutSubtreeIfNeeded()
            precondition(host.view === native)
            precondition(released!.calls == 1,"mount does not fabricate accessibility events")
            fputs("LEGACY ACCESSIBILITY HIDDEN MOUNT PASS\n",stderr)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil,"copied accessibility attachment cleanup")
        fputs("LEGACY ACCESSIBILITY HIDDEN PASS\n",stderr)
        fflush(stderr)
    }
}
