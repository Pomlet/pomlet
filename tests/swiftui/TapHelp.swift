@testable import SwiftUI
import AppKit

private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    weak var view: NSView?
}
private struct Child: NSViewControllerRepresentable {
    let counts: Counts
    func makeCoordinator() -> Counts { counts }
    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        controller.view.toolTip = "original"
        counts.view = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) { counts.updated += 1 }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Counts) { coordinator.dismantled += 1 }
}
@MainActor private final class ActiveButton: NSButton {
    var presses = 0
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { presses += 1 }
    override func mouseUp(with event: NSEvent) {}
}
private struct ButtonChild: NSViewControllerRepresentable {
    let button: ActiveButton
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = button
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
}
private final class Owner {}

@MainActor private func click(_ window: NSWindow, count: Int, point: CGPoint = CGPoint(x: 40, y: 40)) {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: 0)!
        window.sendEvent(event)
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counts = Counts()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered, defer: false)
        var calls = 0
        var tap: NativeTapController? = NativeTapController()
        tap!.updateTap(Child(counts: counts), count: 1) { calls += 1 }
        window.contentView = tap!.view
        window.orderBack(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        click(window, count: 1)
        precondition(calls == 1, "real window event calls retained closure")
        let child = counts.view!
        let recognizer = child.gestureRecognizers[0]
        tap!.updateTap(Child(counts: counts), count: 2) { calls += 10 }
        precondition(counts.made == 1 && counts.updated == 2 && counts.view === child)
        precondition(child.gestureRecognizers.count == 1 && child.gestureRecognizers[0] === recognizer)
        click(window, count: 1)
        precondition(calls == 1)
        click(window, count: 2)
        precondition(calls == 11, "updated count and callback delivered")
        tap!.updateTap(Child(counts: counts), count: 0) { calls += 100 }
        click(window, count: 1)
        precondition(calls == 11)
        tap!.removeTap()
        precondition(child.gestureRecognizers.isEmpty && recognizer.view == nil && recognizer.target == nil && recognizer.delegate == nil)
        tap = nil
        precondition(counts.dismantled == 1)
        window.contentView = nil
        window.orderOut(nil)
        let button = ActiveButton(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let buttonTap = NativeTapController()
        buttonTap.updateTap(ButtonChild(button: button), count: 1) { calls += 100 }
        window.contentView = buttonTap.view
        // An empty button has no useful intrinsic size; give the fixture a real event area.
        button.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        precondition(button.bounds.contains(CGPoint(x: 40, y: 40)))
        window.orderBack(nil)
        click(window, count: 1)
        fputs("control presses=\(button.presses) calls=\(calls) frame=\(button.frame) enabled=\(button.isEnabled)\n", stderr)
        precondition(button.presses == 1 && calls == 11, "active controls retain their mouse handling")
        buttonTap.removeTap()
        let shaped = NativeTapController()
        shaped.updateTap(Child(counts: Counts()).contentShape(RoundedRectangle(cornerRadius: 30)), count: 1) { calls += 1 }
        shaped.view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        shaped.view.layoutSubtreeIfNeeded()
        window.contentView = shaped.view
        click(window, count: 1, point: CGPoint(x: 1, y: 1))
        precondition(calls == 11, "content shape rejects clipped hit corner")
        click(window, count: 1)
        precondition(calls == 12, "content shape interior delivers tap")
        shaped.removeTap()
        window.contentView = nil
        window.orderOut(nil)
        let helps = Counts()
        var help: NativeHelpController? = NativeHelpController()
        help!.updateHelp(Child(counts: helps), text: Text(verbatim: "first help"))
        let helped = helps.view!
        precondition(helped.toolTip == "first help")
        help!.updateHelp(Child(counts: helps), text: Text(verbatim: "second help"))
        precondition(helped.toolTip == "second help" && helps.made == 1 && helps.updated == 2)
        help!.removeHelp()
        precondition(helped.toolTip == "original" && helps.dismantled == 1)
        help = nil
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            var controller: NativeTapController? = NativeTapController()
            controller!.updateTap(Child(counts: Counts()), count: 1) { _ = owner }
            controller!.removeTap()
            controller = nil
        }
        precondition(released == nil, "tap callback capture releases after dismantle")
        print("TapHelp owned PASS")
    }
}
