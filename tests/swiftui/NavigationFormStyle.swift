import SwiftUI
import AppKit

// NavigationStack shows its root, formStyle(_:) styles the forms in its content, and preference,
// focus and scrollContentBackground modifiers keep their content mounted.
private struct Width: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct Tagged: PreferenceKey {
    static let defaultValue = [Int]()
    static func reduce(value: inout [Int], nextValue: () -> [Int]) { value += nextValue() }
}

private struct Opaque: PreferenceKey {
    static let defaultValue: () -> Void = {}
    static func reduce(value: inout () -> Void, nextValue: () -> () -> Void) {}
}

@MainActor private var styledForms = 0

private struct CountingFormStyle: FormStyle {
    func makeBody(configuration: Configuration) -> some View {
        styledForms += 1
        return VStack { configuration.content }
    }
}

private struct Settings: View {
    @FocusState private var editing: Bool
    @FocusState private var field: Int?
    @AccessibilityFocusState private var spoken: Int?
    @State private var on = true
    let changed: (CGFloat) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Toggle(isOn: $on) { Text(verbatim: "Show hints") }
                    .focused($editing)
                    .focused($field, equals: 1)
                    .accessibilityFocused($spoken, equals: 1)
                    .preference(key: Width.self, value: 120)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
        .onPreferenceChange(Width.self, perform: changed)
    }
}

@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared

        var path = NavigationPath()
        precondition(path.isEmpty)
        path.append(3)
        path.append("detail")
        precondition(path.count == 2 && path == NavigationPath([AnyHashable(3), AnyHashable("detail")]))
        path.removeLast()
        precondition(path.count == 1 && path != NavigationPath())

        precondition(Width._preferenceValuesEqual(1, 1) && !Width._preferenceValuesEqual(1, 2))
        precondition(Tagged._preferenceValuesEqual([1], [1]) && !Tagged._includesRemovedValues && !Tagged._isReadableByHost)
        precondition(!Opaque._preferenceValuesEqual({}, {}))

        let host = NSHostingController(rootView: Settings(changed: { _ in }))
        host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        host.view.layoutSubtreeIfNeeded()
        let toggles = views(NSButton.self, in: host.view)
        precondition(toggles.count == 1 && toggles[0].state == .on)

        let styled = NSHostingController(rootView: Form { Text(verbatim: "Row") }.formStyle(CountingFormStyle()))
        styled.view.layoutSubtreeIfNeeded()
        precondition(styledForms == 1 && views(NSTextField.self, in: styled.view).count == 1)

        let stack = NSHostingController(rootView: NavigationStack(path: .constant([1, 2])) { Text(verbatim: "Root") })
        precondition(views(NSTextField.self, in: stack.view).map(\.stringValue) == ["Root"])
        print("NavigationStack roots, NavigationPath, form styles, preference and focus modifiers: PASS")
    }
}
