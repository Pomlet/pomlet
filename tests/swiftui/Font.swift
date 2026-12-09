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
        precondition(Font.TextStyle.allCases.count == 11)
        for style in Font.TextStyle.allCases { precondition(Font.system(style) == Font.system(style, design: .default)) }
        precondition(Font.system(.title) == .title && Font.system(.headline) == .headline)
        let titleHost = NSHostingController(rootView: Text(verbatim: "Style").font(.system(.title, weight: .bold)))
        let titleField = titleHost.view.subviews[0] as! NSTextField
        precondition(titleField.font!.pointSize == 22)
        let custom = NSHostingController(rootView: Text(verbatim: "Custom").font(.custom(native.fontName, size: 15, relativeTo: .body)))
        let customField = custom.view.subviews[0] as! NSTextField
        precondition(customField.font!.fontName == native.fontName && customField.font!.pointSize == 15)
        precondition(Font.custom(native.fontName, fixedSize: 15) == .custom(native.fontName, size: 15))
        let mono = NSHostingController(rootView: Text(verbatim: "Mono").font(.body.monospaced()))
        let monoField = mono.view.subviews[0] as! NSTextField
        precondition(monoField.font!.isFixedPitch && monoField.font!.pointSize == 13)
        let digits = NSHostingController(rootView: Text(verbatim: "12").font(.callout.monospacedDigit()))
        precondition((digits.view.subviews[0] as! NSTextField).font!.pointSize == 12)
        let italic = NSHostingController(rootView: Text(verbatim: "Italic").font(.body.italic()))
        precondition((italic.view.subviews[0] as! NSTextField).font!.pointSize == 13)
        struct Metric { @ScaledMetric(relativeTo: .caption) var inset: CGFloat = 6; @ScaledMetric var gap = 4.0 }
        precondition(Metric().inset == 6 && Metric().gap == 4)
        print("Mac font styles, immutable weights, CoreText face preservation and updates: PASS")
    }
}
