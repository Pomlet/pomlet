import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private struct NativeBorderedStyle: PrimitiveButtonStyle {
    @MainActor func makeBody(configuration: Configuration) -> some View {
        Button(action: configuration.trigger) { configuration.label }
    }
}

@MainActor private final class LabelUpdates {
    var callbacks = 0
}

@MainActor private final class StableLabelView: NSView {
    var content = 0
}

private struct StableLabel: NSViewRepresentable {
    let updates: LabelUpdates
    let content: Int
    let size: CGSize

    func makeNSView(context: Context) -> StableLabelView { StableLabelView() }
    func updateNSView(_ view: StableLabelView, context: Context) {
        updates.callbacks += 1
        if view.content != content {
            view.content = content
            view.needsDisplay = true
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: StableLabelView, context: Context) -> CGSize? { size }
}

@main private struct ProbeMain {
    @MainActor private static func checkStableUpdates() {
        let updates = LabelUpdates()
        var activations = 0
        func root(_ content: Int, size: CGSize = CGSize(width: 40, height: 18), action: @escaping () -> Void) -> some View {
            Button(action: action) { StableLabel(updates: updates, content: content, size: size) }
                .buttonStyle(PlainButtonStyle())
        }
        func clear(_ view: NSView) {
            view.needsDisplay = false
            for child in view.subviews { clear(child) }
        }
        func findButton(_ view: NSView) -> NSButton? {
            if let button = view as? NSButton { return button }
            return view.subviews.lazy.compactMap(findButton).first
        }
        func findLabel(_ view: NSView) -> StableLabelView? {
            if let label = view as? StableLabelView { return label }
            return view.subviews.lazy.compactMap(findLabel).first
        }
        let host = NSHostingController(rootView: root(1, action: { activations += 1 }))
        host.view.frame = CGRect(x: 0, y: 0, width: 100, height: 52)
        host.rootView = root(1, action: { activations += 1 })
        let button = findButton(host.view)!
        let label = findLabel(button)!
        let container = button.subviews[0]
        let initialFrame = container.frame
        let innerFrame = container.subviews[0].frame
        for _ in 0..<8 {
            clear(button)
            let callbacks = updates.callbacks
            host.rootView = root(1, action: { activations += 10 })
            precondition(updates.callbacks > callbacks, "Identical layout must still update label contents")
            precondition(findButton(host.view) === button && findLabel(button) === label)
            precondition(!button.needsDisplay && !container.needsDisplay && !label.needsDisplay,
                         "Identical border and label geometry must not request redraw")
        }
        button.performClick(nil)
        precondition(activations == 10, "Identical layout must replace the action")

        clear(button)
        host.rootView = root(2, action: {})
        precondition(label.content == 2 && label.needsDisplay,
                     "Content changes at identical geometry must preserve label damage")
        label.needsDisplay = true
        host.rootView = root(2, action: {})
        precondition(label.needsDisplay, "Existing label damage must survive unchanged updates")

        button.isBordered = true
        clear(button)
        host.rootView = root(2, action: {})
        precondition(!button.isBordered && button.needsDisplay,
                     "An externally changed border must be restored and redrawn")

        container.frame.origin.x += 7
        clear(button)
        host.rootView = root(2, action: {})
        precondition(container.frame == initialFrame && container.needsDisplay,
                     "Externally changed label frame must be restored with damage")
        container.bounds.origin.x += 3
        clear(button)
        host.rootView = root(2, action: {})
        precondition(container.subviews[0].frame == container.bounds && container.needsDisplay,
                     "Changed container bounds must update and dirty inner layout")
        container.bounds.origin = .zero
        container.subviews[0].frame.origin.x += 4
        clear(button)
        host.rootView = root(2, action: {})
        precondition(container.subviews[0].frame == innerFrame && container.needsDisplay,
                     "Externally changed inner frame must be restored")

        clear(button)
        button.frame.size.width += 20
        precondition(container.frame.origin.x == initialFrame.origin.x + 10 && container.needsDisplay,
                     "Parent resize must recenter and redraw the label")
        clear(button)
        host.rootView = root(2, size: CGSize(width: 60, height: 22), action: {})
        precondition(container.frame.size == CGSize(width: 60, height: 22) && container.needsDisplay,
                     "Changed label measurement must update geometry and damage")
        print("ButtonStyle stable callbacks/action, geometry, content damage and resize PASS")
    }

    @MainActor static func main() {
        _ = NSApplication.shared
        checkStableUpdates()
        var activations = 0

        func nativeButtons(_ view: NSView) -> [NSButton] {
            (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(nativeButtons)
        }

        func labels(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(labels)
        }

        func plainContent(_ text: String, _ action: @escaping () -> Void) -> some View {
            Button(action: action) { Text(text) }.buttonStyle(PlainButtonStyle())
        }

        let host = NSHostingController(rootView: plainContent("First", { activations += 1 }))
        let initial = nativeButtons(host.view)
        precondition(initial.count == 1 && !initial[0].isBordered)
        precondition(labels(initial[0]).contains { $0.stringValue == "First" })
        initial[0].performClick(nil)
        precondition(activations == 1)

        host.rootView = plainContent("Updated", { activations += 10 })
        let updated = nativeButtons(host.view)
        precondition(updated.count == 1 && updated[0] === initial[0] && !updated[0].isBordered)
        precondition(labels(updated[0]).contains { $0.stringValue == "Updated" })
        updated[0].performClick(nil)
        precondition(activations == 11)

        let siblings = NSHostingController(rootView: VStack {
            TupleView((
                Button(action: { activations += 100 }) { Text("Inherited") },
                Button(action: { activations += 1000 }) { Text("Nearest") }.buttonStyle(NativeBorderedStyle())
            ))
        }.buttonStyle(PlainButtonStyle()))
        let siblingButtons = nativeButtons(siblings.view)
        precondition(siblingButtons.count == 2)
        precondition(!siblingButtons[0].isBordered && siblingButtons[1].isBordered)
        siblingButtons[0].performClick(nil)
        siblingButtons[1].performClick(nil)
        precondition(activations == 1111)

        let ordinary = NSHostingController(rootView: Button(action: {}) { Text("Default") })
        precondition(nativeButtons(ordinary.view).count == 1 && nativeButtons(ordinary.view)[0].isBordered)
        print("Plain and custom primitive button styles, native activation, label updates, retained identity, inheritance and scope isolation: PASS")
    }
}
