import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

func modifierValues(_ text: Text) -> [Any] {
    let modifiers = Mirror(reflecting: text).children.first { $0.label == "modifiers" }!.value
    return Mirror(reflecting: modifiers).children.map { $0.value }
}
func spacingValues(_ text: Text) -> [CGFloat] {
    modifierValues(text).compactMap { modifier in
        let children = Mirror(reflecting: modifier).children
        guard let associated = children.first, associated.label == "tracking" else { return nil }
        return associated.value as? CGFloat
    }
}
func providerObject(_ font: Font) -> AnyObject {
    let provider = Mirror(reflecting: font).children.first { $0.label == "provider" }!.value
    precondition(Mirror(reflecting: provider).displayStyle == .class)
    return provider as AnyObject
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Text>.size == 32)
        precondition(MemoryLayout<Text>.stride == 32)
        precondition(MemoryLayout<Text>.alignment == 8)
        let original = Text(verbatim: "label with enough bytes for retained string storage").font(.system(size: 23))
        let tracked = original.tracking(1.75)
        let colored = tracked.foregroundColor(.red)
        let copies = [colored, colored]
        precondition(modifierValues(original).count == 1)
        precondition(modifierValues(tracked).count == 2)
        precondition(modifierValues(copies[1]).count == 3)
        precondition(spacingValues(original).isEmpty)
        precondition(spacingValues(copies[1]) == [1.75])
        precondition(spacingValues(tracked.tracking(-0.5)) == [1.75, -0.5])
        precondition(spacingValues(Text(verbatim: "zero").tracking(0)) == [0])
        precondition(spacingValues(Text(verbatim: "nan").tracking(.nan))[0].isNaN)
        let button = Button(action: {}) { copies[1] }
        let host = NSHostingController(rootView: button)
        host.view.layoutSubtreeIfNeeded()
        weak var retained: AnyObject?
        var surviving: Text?
        autoreleasepool {
            let font = Font.system(size: 27)
            retained = providerObject(font)
            let text = Text(verbatim: "retained font").font(font).tracking(1.5)
            let copies = [text, text]
            surviving = copies[1].foregroundColor(.blue)
        }
        precondition(retained != nil, "tracking result retains prior font modifier after original scope ends")
        precondition(spacingValues(surviving!) == [1.5])
        surviving = nil
        precondition(retained == nil, "tracking result releases copied prior modifiers")
        fputs("TEXT TRACKING PASS\n", stderr)
    }
}
