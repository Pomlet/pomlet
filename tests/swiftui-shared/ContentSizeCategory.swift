import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
private struct CategoryView: View {
    @Environment(\.sizeCategory) var category
    var body: Color { category.isAccessibilityCategory ? Color.red : Color.blue }
}
@main private struct Probe {
    static func bodyType<V: View>(_: V.Type) -> Any.Type { V.Body.self }
    @MainActor static func main() {
        fputs("CATEGORY ENTER\n", stderr)
        _ = NSApplication.shared
        precondition(MemoryLayout<ContentSizeCategory>.size == 1)
        precondition(ContentSizeCategory.allCases.count == 12)
        let cases = ContentSizeCategory.allCases
        precondition(Set(cases).count == 12)
        for (index, category) in cases.enumerated() {
            precondition(category.isAccessibilityCategory == (index >= 7))
            if index > 0 { precondition(cases[index-1] < category) }
        }
        var values = EnvironmentValues()
        precondition(values.sizeCategory == .large)
        let copy = values
        let keyPath = \EnvironmentValues.sizeCategory
        values[keyPath: keyPath] = .accessibilityExtraExtraExtraLarge
        precondition(copy.sizeCategory == .large && values.sizeCategory == .accessibilityExtraExtraExtraLarge)
        let environment = Environment<ContentSizeCategory>(keyPath)
        let environmentCopy = environment
        precondition(environment.wrappedValue == .large && environmentCopy.wrappedValue == .large)
        precondition(bodyType(CategoryView.self) == Color.self)
        precondition(!CategoryView().category.isAccessibilityCategory)
        _ = CategoryView().body
        print("SDK content-size cases, hash/order/accessibility, environment keypath value copies and custom Body: PASS")
    }
}
