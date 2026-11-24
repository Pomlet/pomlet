@testable import SwiftUI
import AppKit
import CoreText
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let styles: [(Font, CGFloat)] = [(.largeTitle, 26), (.title, 22), (.title2, 17), (.title3, 15), (.headline, 13), (.subheadline, 11), (.body, 13), (.callout, 12), (.footnote, 10), (.caption, 10), (.caption2, 10)]
        for (style, size) in styles {
            let host = NSHostingController(rootView: Text(verbatim: "Font style").font(style))
            let field = host.view.subviews[0] as! NSTextField
            precondition(field.font!.pointSize == size)
        }
        let original = Font.system(size: 18)
        precondition(original.bold() == original.weight(.bold) && original != original.bold())
        let native = NSFont.systemFont(ofSize: 19)
        let nativeFont = Font(unsafeBitCast(native, to: CTFont.self))
        let host = NSHostingController(rootView: Text(verbatim: "Native font").font(nativeFont))
        let field = host.view.subviews[0] as! NSTextField
        precondition(field.font!.fontName == native.fontName && field.font!.pointSize == 19)
        host.rootView = Text(verbatim: "Body font").font(.body)
        precondition(field.font!.pointSize == 13)
        host.rootView = Text(verbatim: "Cleared font").font(nativeFont).font(nil)
        precondition(field.font!.pointSize == 13)
        print("Mac font styles, immutable weights, CoreText face preservation and updates: PASS")
    }
}
