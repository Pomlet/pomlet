import SwiftUI
import AppKit

final class Owner {}

struct MaskValue: View {
    let owner: Owner
    var body: some View { Color.black.opacity(0.5) }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_MaskEffect<Color>>.size == MemoryLayout<Color>.size)
        precondition(MemoryLayout<_MaskAlignmentEffect<Color>>.size == MemoryLayout<Alignment>.size + MemoryLayout<Color>.size)
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let legacy = _MaskEffect(mask: MaskValue(owner: owner))
            let aligned = _MaskAlignmentEffect(alignment: Alignment(horizontal: .trailing, vertical: .bottom), mask: legacy.mask)
            let copy = aligned
            precondition(copy.mask.owner === owner)
            let host = NSHostingController(rootView: Color.red.mask(copy.mask))
            host.view.layoutSubtreeIfNeeded()
            let second = NSHostingController(rootView: Color.red.mask(alignment: Alignment(horizontal: .trailing, vertical: .center)) { copy.mask })
            second.view.layoutSubtreeIfNeeded()
            precondition(released === owner)
            fputs("Mask SDK mount PASS\n",stderr)
        }
        precondition(released == nil,"mask value ownership cleanup")
        print("Mask SDK PASS")
    }
}
