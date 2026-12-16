import SwiftUI
import AppKit

// Environment values have their documented defaults, their writable key paths round-trip through
// EnvironmentValues, and environment(_:_:) writes through them keep the content mounted.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

private func roundTrip<Value: Equatable>(_ keyPath: WritableKeyPath<EnvironmentValues, Value>, _ value: Value) {
    var environment = EnvironmentValues()
    environment[keyPath: keyPath] = value
    precondition(environment[keyPath: keyPath] == value)
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared

        let defaults = EnvironmentValues()
        precondition(defaults.controlSize == .regular && defaults.imageScale == .medium && defaults.truncationMode == .tail)
        precondition(defaults.textCase == nil && defaults.lineSpacing == 0 && defaults.minimumScaleFactor == 1)
        precondition(defaults.tint == nil && defaults.accentColor == nil && defaults.tintColor == nil)
        precondition(defaults.scenePhase == .active && defaults.appearsActive && defaults.colorSchemeContrast == .standard)
        precondition(defaults.displayScale > 0 && defaults.tabBarPlacement == nil && defaults.contentTransition == .identity)
        precondition(ScenePhase.background < .inactive && ScenePhase.inactive < .active)

        roundTrip(\.controlSize, .small)
        roundTrip(\.imageScale, .large)
        roundTrip(\.truncationMode, .middle)
        roundTrip(\.textCase, .uppercase)
        roundTrip(\.lineSpacing, 4)
        roundTrip(\.minimumScaleFactor, 0.5)
        roundTrip(\.accentColor, .red)
        roundTrip(\.tintColor, .blue)
        roundTrip(\.scenePhase, .background)
        roundTrip(\.appearsActive, false)
        roundTrip(\.font, .body)

        var environment = EnvironmentValues()
        environment.tint = AnyShapeStyle(Color.red)
        precondition(environment.tint != nil)
        defaults.dismiss()
        defaults.dismissWindow()

        let host = NSHostingController(rootView: Text(verbatim: "Label")
            .environment(\.font, .headline)
            .environment(\.controlSize, .small)
            .environment(\.tint, AnyShapeStyle(Color.orange))
            .environment(\.textCase, nil))
        host.view.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
        host.view.layoutSubtreeIfNeeded()
        precondition(views(NSTextField.self, in: host.view).map(\.stringValue) == ["Label"])
        print("environment defaults, key path round trips and environment writes: PASS")
    }
}
