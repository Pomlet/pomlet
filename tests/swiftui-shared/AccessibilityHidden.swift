import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let image = NSImage(size: CGSize(width: 32, height: 24))
        func content(_ hidden: Bool) -> some View {
            Image(nsImage: image).accessibilityHidden(hidden).accessibilityAddTraits(.isImage).accessibilityHidden(!hidden)
        }
        func imageViews(_ view: NSView) -> [NSImageView] {
            (view as? NSImageView).map { [$0] } ?? view.subviews.flatMap(imageViews)
        }
        let original = content(true)
        let copies = [original, original]
        let host = NSHostingController(rootView: copies[1])
        let native = imageViews(host.view).first!
        precondition(native.image === image)
        host.rootView = content(false)
        precondition(imageViews(host.view).first === native && native.image === image)
        let extra = Image(nsImage: image).accessibilityAddTraits(.isImage).accessibilityHidden(true)
        let extraCopies = [extra, extra]
        let second = NSHostingController(rootView: extraCopies[0])
        precondition(imageViews(second.view).first!.image === image)
        fputs("AccessibilityHidden SDK overloads, owned modifier/image copies, native image identity and root updates: PASS; AX effects pending\n", stderr)
        fflush(stderr)
    }
}
