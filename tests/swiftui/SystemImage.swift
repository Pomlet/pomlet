@testable import SwiftUI
import AppKit
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let image = Image(systemName: "chevron.down")
        precondition(image == Image(systemName: "chevron.down") && image != Image(systemName: "chevron.up"))
        precondition(image != Image("chevron.down"))
        let resized = image.resizable(capInsets: EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4), resizingMode: .stretch)
        precondition(resized != image && resized == image.resizable(capInsets: EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4), resizingMode: .stretch))
        let copies = [image, image, resized, resized]
        func views(_ view: NSView) -> [NSImageView] {
            (view as? NSImageView).map { [$0] } ?? view.subviews.flatMap(views)
        }
        let host = NSHostingController(rootView: copies[0])
        let native = views(host.view).first!
        host.rootView = copies[2]
        precondition(views(host.view).first === native)
        for _ in 0..<64 {
            let array = [Image(systemName: "chevron.down"), Image(systemName: "chevron.up").resizable()]
            precondition(array[0] == image && array[1] != image)
        }
        weak var owned: AnyImageProviderBox?
        var retained: [Image]?
        do {
            let temporary = Image(systemName: "chevron.down")
            owned = temporary.provider
            retained = [temporary, temporary]
        }
        precondition(owned != nil && retained!.count == 2 && retained![0] == image)
        retained = nil
        precondition(owned == nil)
        precondition(EnvironmentValues().isEnabled)
        fputs("System Image SDK constructor, distinct source identity, owned array copies, resizing and native view lifecycle: PASS; SF rasterization pending\n", stderr)
        fflush(stderr)
    }
}
