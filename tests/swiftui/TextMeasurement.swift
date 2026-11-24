@testable import SwiftUI
import AppKit

func near(_ lhs: CGFloat, _ rhs: CGFloat) -> Bool { abs(Double(lhs)-Double(rhs)) < 0.1 }

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let original = Text(verbatim: "fixture").font(.system(size: 13))
        let mount = HostedControllerMount(NativeTextContent(text: original))
        let field = mount.controller.view as! NSTextField
        let control = NSAttributedString(string: "fixture", attributes: [.font: field.font!]).size()
        let ideal = mount.measure(ProposedViewSize(width: nil, height: nil))!
        precondition(near(ideal.width, ceil(control.width)) && near(ideal.height, ceil(control.height)))
        precondition(ideal.width < 100 && ideal.height < 40, "actual text metrics replace initial 320x24 field frame")
        precondition(mount.measure(ProposedViewSize(width: CGFloat(Double.infinity), height: CGFloat(Double.infinity))) == ideal)
        precondition(mount.measure(ProposedViewSize(width: 0, height: 0)) == .zero)

        let variable = Text(verbatim: "WiA").font(.system(size: 20))
        mount.update(NativeTextContent(text: variable))
        let natural = mount.measure(ProposedViewSize(width: nil, height: nil))!
        mount.update(NativeTextContent(text: variable.tracking(4)))
        let tracked = mount.measure(ProposedViewSize(width: nil, height: nil))!
        precondition(near(tracked.width-natural.width, 12))
        precondition(mount.controller.view === field)
        let narrow = mount.measure(ProposedViewSize(width: 20, height: nil))!
        precondition(narrow.width <= 20 && narrow.height > tracked.height, "finite proposal wraps actual tracked glyphs")
        mount.update(NativeTextContent(text: variable.tracking(-2)))
        precondition(near(mount.measure(ProposedViewSize(width: nil, height: nil))!.width-natural.width, -6))

        mount.update(NativeTextContent(text: Text(verbatim: "WiA\nB").font(.system(size: 20))))
        let multiline = mount.measure(ProposedViewSize(width: nil, height: nil))!
        precondition(near(multiline.width, natural.width))
        precondition(multiline.height > natural.height)
        let oneLine = mount.measure(ProposedViewSize(width: 50, height: 10))!
        precondition(oneLine.height >= natural.height && oneLine.height < multiline.height)
        mount.update(NativeTextContent(text: original))
        precondition(mount.measure(ProposedViewSize(width: nil, height: nil)) == ideal)
        precondition(mount.controller.view === field)
        for size in [CGFloat(13), 20] {
            mount.update(NativeTextContent(text: Text(verbatim: "").font(.system(size: size))))
            let empty = mount.measure(ProposedViewSize(width: nil, height: nil))!
            precondition(empty.width == 0 && empty.height == ceil(NSLayoutManager().defaultLineHeight(for: field.font!)))
            precondition(mount.measure(ProposedViewSize(width: 0, height: 0)) == .zero)
        }
        fputs("TEXT MEASUREMENT PASS\n", stderr)
    }
}
