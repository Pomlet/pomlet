import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

func providerObject(_ font: Font) -> AnyObject {
    let provider = Mirror(reflecting: font).children.first { $0.label == "provider" }!.value
    precondition(Mirror(reflecting: provider).displayStyle == .class)
    return provider as AnyObject
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Font>.size == 8)
        precondition(MemoryLayout<Font?>.size == 8)
        let keyPath: WritableKeyPath<EnvironmentValues, Font?> = \.font
        var environment = EnvironmentValues()
        precondition(environment.font == nil && environment[keyPath: keyPath] == nil)
        let first = Font.system(size: 23)
        let second = Font.system(size: 31, weight: .bold)
        environment[keyPath: keyPath] = first
        precondition(environment.font == first)
        var copied = environment
        copied[keyPath: keyPath] = second
        precondition(copied.font == second && environment.font == first, "copy mutations preserve original environment")
        environment[keyPath: keyPath] = nil
        precondition(environment.font == nil && copied.font == second)
        copied.font = nil
        precondition(copied[keyPath: keyPath] == nil)
        weak var retained: AnyObject?
        var surviving = EnvironmentValues()
        autoreleasepool {
            let font = Font.system(size: 27)
            retained = providerObject(font)
            var original = EnvironmentValues()
            original.font = font
            surviving = original
            original.font = nil
        }
        precondition(retained != nil, "copied environment owns provider after original font scope ends")
        autoreleasepool {
            precondition(providerObject(surviving.font!) === retained)
            surviving.font = nil
            precondition(surviving.font == nil)
            surviving = EnvironmentValues()
        }
        precondition(retained == nil, "releasing final environment releases font provider")
        fputs("ENVIRONMENT FONT PASS\n", stderr)
    }
}
