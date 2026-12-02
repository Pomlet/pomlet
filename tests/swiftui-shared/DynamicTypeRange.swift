import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

func transform<R: RangeExpression>(_ range: R, expected: [Int]) where R.Bound == DynamicTypeSize {
    let view = Text(verbatim: "dynamic").dynamicTypeSize(range)
    guard let typed = view as? ModifiedContent<Text, _EnvironmentKeyTransformModifier<DynamicTypeSize>> else {
        preconditionFailure("SDK underlying range modifier")
    }
    let cases = DynamicTypeSize.allCases
    for (index, input) in cases.enumerated() {
        var value = input
        typed.modifier.transform(&value)
        precondition(value == cases[expected[index]], "range clamps the input to its included bounds")
        var environment = EnvironmentValues()
        environment[keyPath: typed.modifier.keyPath] = value
        precondition(environment.dynamicTypeSize == value)
    }
}
final class Owner { var mounts = 0 }
struct Child: NSViewControllerRepresentable {
    let owner: Owner
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: .zero)
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {
        owner.mounts += 1
    }
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let cases = DynamicTypeSize.allCases
        precondition(cases.count == 12)
        precondition(MemoryLayout<DynamicTypeSize>.size == 1)
        precondition(MemoryLayout<DynamicTypeSize>.stride == 1)
        precondition(MemoryLayout<DynamicTypeSize>.alignment == 1)
        for (index, item) in cases.enumerated() {
            var value = item
            withUnsafeBytes(of: &value) { precondition($0[0] == index, "enum case tag matches SDK") }
            precondition(item.isAccessibilitySize == (index >= 7))
            for (otherIndex, other) in cases.enumerated() {
                precondition((item < other) == (index < otherIndex))
                precondition((item == other) == (index == otherIndex))
            }
            var environment = EnvironmentValues()
            environment.dynamicTypeSize = item
            precondition(environment.sizeCategory == ContentSizeCategory.allCases[index])
            let next = (index + 1) % cases.count
            environment.sizeCategory = ContentSizeCategory.allCases[next]
            precondition(environment.dynamicTypeSize == cases[next])
        }
        precondition(EnvironmentValues().dynamicTypeSize == .large)
        transform(DynamicTypeSize.small..<DynamicTypeSize.xxxLarge, expected: [1,1,2,3,4,5,5,5,5,5,5,5])
        transform(DynamicTypeSize.large...DynamicTypeSize.xxLarge, expected: [3,3,3,3,4,5,5,5,5,5,5,5])
        transform(...DynamicTypeSize.medium, expected: [0,1,2,2,2,2,2,2,2,2,2,2])
        transform(..<DynamicTypeSize.medium, expected: [0,1,1,1,1,1,1,1,1,1,1,1])
        transform(DynamicTypeSize.xLarge..., expected: [4,4,4,4,4,5,6,7,8,9,10,11])
        transform(DynamicTypeSize.small..<DynamicTypeSize.small, expected: Array(repeating: 0, count: 12))
        transform(..<DynamicTypeSize.xSmall, expected: Array(repeating: 0, count: 12))
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let content = Child(owner: owner).dynamicTypeSize(DynamicTypeSize.small...DynamicTypeSize.xxxLarge)
            let copies = [content, content]
            let host = NSHostingController(rootView: copies[1])
            host.view.layoutSubtreeIfNeeded()
            precondition(owner.mounts > 0, "range modifier mounts retained child")
        }
        precondition(released == nil, "range modifier releases its retained child")
        fputs("DYNAMIC TYPE RANGE PASS\n", stderr)
    }
}
