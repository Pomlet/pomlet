import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private struct MetadataView: View {
    let label: String
    let isBold: Bool

    var body: some View {
        Group { Text(verbatim: label) }
            .modifier(_ForegroundStyleModifier(style: Color.red))
            .modifier(_BackgroundStyleModifier(style: Color.blue, ignoresSafeAreaEdges: .top))
            .modifier(_EnvironmentKeyWritingModifier(keyPath: \.colorScheme, value: ColorScheme.dark))
            .modifier(_EnvironmentKeyTransformModifier(keyPath: \.colorScheme) { $0 = .dark })
            .bold(isBold)
            .interactiveDismissDisabled(true)
            .accessibilityElement(children: .combine)
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_ForegroundStyleModifier<Color>>.size == 8)
        precondition(MemoryLayout<_BackgroundStyleModifier<Color>>.size == 9)
        precondition(MemoryLayout<_EnvironmentKeyWritingModifier<ColorScheme>>.size == 9)
        precondition(MemoryLayout<_EnvironmentKeyTransformModifier<ColorScheme>>.size == 24)
        let foreground = _ForegroundStyleModifier(style: Color.red)
        let background = _BackgroundStyleModifier(style: Color.blue, ignoresSafeAreaEdges: .top)
        precondition(foreground.style == Color.red && background.style == Color.blue && background.ignoresSafeAreaEdges == .top)
        let write = _EnvironmentKeyWritingModifier(keyPath: \.colorScheme, value: ColorScheme.dark)
        precondition(write.keyPath == \EnvironmentValues.colorScheme && write.value == .dark)
        let transform = _EnvironmentKeyTransformModifier(keyPath: \.colorScheme) { $0 = .dark }
        var scheme = ColorScheme.light
        transform.transform(&scheme)
        precondition(scheme == .dark)
        precondition(AccessibilityChildBehavior.ignore != .contain && AccessibilityChildBehavior.contain != .combine)

        func bodyType<Content: View>(_ type: Content.Type) -> Any.Type { Content.Body.self }
        print("Resolved modifier body: \(String(reflecting: bodyType(MetadataView.self)))")

        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }

        let host = NSHostingController(rootView: MetadataView(label: "Metadata content", isBold: true).body)
        let label = fields(host.view).first!
        precondition(label.stringValue == "Metadata content")
        host.rootView = MetadataView(label: "Updated metadata content", isBold: false).body
        precondition(fields(host.view).first === label && label.stringValue == "Updated metadata content")
        print("Style and environment modifier layouts, constructor fields, transform closure, opaque metadata and preserved native content: PASS; effects pending")
    }
}
