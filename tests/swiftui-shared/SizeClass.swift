import Foundation
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@main private struct Main {
    static func main() {
        precondition(MemoryLayout<UserInterfaceSizeClass>.size == 1)
        precondition(MemoryLayout<UserInterfaceSizeClass?>.size == 1)
        let cases: Set<UserInterfaceSizeClass?> = [.compact, .regular, nil]
        precondition(cases.count == 3 && cases.contains(.compact) && cases.contains(.regular) && cases.contains(nil))
        precondition(UserInterfaceSizeClass.compact != .regular)

        var environment = EnvironmentValues()
        precondition(environment.horizontalSizeClass == .regular && environment.verticalSizeClass == .regular)
        let original = environment
        environment.horizontalSizeClass = .compact
        environment.verticalSizeClass = nil
        precondition(environment.horizontalSizeClass == .compact && environment.verticalSizeClass == nil)
        precondition(original.horizontalSizeClass == .regular && original.verticalSizeClass == .regular)

        let horizontal = \EnvironmentValues.horizontalSizeClass
        let vertical = \EnvironmentValues.verticalSizeClass
        environment[keyPath: horizontal] = .regular
        environment[keyPath: vertical] = .compact
        precondition(environment[keyPath: horizontal] == .regular && environment[keyPath: vertical] == .compact)
        var copy = environment
        copy[keyPath: horizontal] = nil
        copy[keyPath: vertical] = .regular
        precondition(copy.horizontalSizeClass == nil && copy.verticalSizeClass == .regular)
        precondition(environment.horizontalSizeClass == .regular && environment.verticalSizeClass == .compact)
        print("Size class optional metadata, equality/hash, environment defaults, writes, keypaths and value copy isolation: PASS")
    }
}
