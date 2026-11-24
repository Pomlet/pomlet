import AppKit

@MainActor private final class Events {
    var values: [String] = []
    var released = 0
    var notificationReleaseCounts: [Int] = []
}

@MainActor private final class Child: NSView {
    let events: Events
    var verifyAttachedParent = false
    var verifyWindowAddition = false

    init(events: Events, frame: CGRect) {
        self.events = events
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    deinit { MainActor.assumeIsolated { events.released += 1 } }

    override func viewWillMove(toSuperview newSuperview: NSView?) {
        events.values.append("willSuperview")
        events.notificationReleaseCounts.append(events.released)
        super.viewWillMove(toSuperview: newSuperview)
    }

    override func viewDidMoveToSuperview() {
        events.values.append("didSuperview")
        events.notificationReleaseCounts.append(events.released)
        if verifyAttachedParent {
            precondition(superview?.window != nil && window == nil)
        }
        super.viewDidMoveToSuperview()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        events.values.append("willWindow")
        if verifyWindowAddition { precondition(window == nil && newWindow != nil) }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        events.values.append("didWindow")
        if verifyWindowAddition { precondition(window != nil) }
        super.viewDidMoveToWindow()
    }
}

@MainActor private final class Parent: NSView {
    let events: Events
    var fillAddedChild = false
    var verifyAttachedChild = false
    var removeAddedChild = false
    var releaseCallerChild: (() -> Void)?

    init(events: Events, frame: CGRect) {
        self.events = events
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override func didAddSubview(_ subview: NSView) {
        events.values.append("didAdd")
        precondition(subview.superview === self && subviews.contains { $0 === subview })
        if verifyAttachedChild {
            precondition(window != nil && subview.window == nil)
        }
        if fillAddedChild { subview.frame = bounds }
        if removeAddedChild {
            releaseCallerChild?()
            subview.removeFromSuperview()
        }
        super.didAddSubview(subview)
    }
}

@main private struct SubviewCallbacks {
    @MainActor static func main() {
        _ = NSApplication.shared
        let events = Events()
        let parent = Parent(events: events, frame: CGRect(x: 0, y: 0, width: 640, height: 480))
        parent.fillAddedChild = true
        let pane = Child(events: events, frame: .zero)
        pane.autoresizingMask = [.width, .height]
        parent.addSubview(pane)
        precondition(events.values == ["willSuperview", "didAdd", "didSuperview"])
        precondition(pane.frame == parent.bounds)
        events.values = []
        parent.addSubview(pane)
        precondition(events.values.isEmpty, "same-parent reorder must not emit hierarchy hooks")

        let editor = NSView(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
        editor.autoresizingMask = [.width, .height]
        pane.addSubview(editor)
        parent.frame.size = CGSize(width: 976, height: 855)
        precondition(pane.frame == parent.bounds && editor.frame == pane.bounds,
                     "didAdd initializes the zero pane before its flexible editor attaches")

        let lifetimeEvents = Events()
        let lifetimeParent = Parent(events: lifetimeEvents, frame: .zero)
        weak var weakChild: Child?
        autoreleasepool {
            do {
                let temporary = Child(events: lifetimeEvents, frame: .zero)
                lifetimeParent.addSubview(temporary)
                weakChild = temporary
            }
            precondition(weakChild != nil && lifetimeEvents.released == 0)
            weakChild?.removeFromSuperview()
        }
        precondition(weakChild == nil && lifetimeEvents.released == 1)

        let removedEvents = Events()
        let removingParent = Parent(events: removedEvents, frame: .zero)
        removingParent.removeAddedChild = true
        weak var weakRemoved: Child?
        autoreleasepool {
            var temporary: Child? = Child(events: removedEvents, frame: .zero)
            weakRemoved = temporary
            removingParent.releaseCallerChild = { temporary = nil }
            removingParent.addSubview(temporary!)
            removingParent.releaseCallerChild = nil
            precondition(removedEvents.values.contains("didSuperview") &&
                         removedEvents.notificationReleaseCounts.allSatisfy { $0 == 0 },
                         "the removed child must survive the outer hierarchy notifications")
        }
        precondition(weakRemoved == nil && removedEvents.released == 1)
        print("DETACHED SUBVIEW CALLBACKS AND LIFETIME PASS")

        let windowEvents = Events()
        let attachedParent = Parent(events: windowEvents, frame: CGRect(x: 0, y: 0, width: 640, height: 480))
        let window = NSWindow(contentRect: attachedParent.bounds, styleMask: [], backing: .buffered, defer: false)
        window.contentView = attachedParent
        attachedParent.verifyAttachedChild = true
        let child = Child(events: windowEvents, frame: .zero)
        child.verifyAttachedParent = true
        child.verifyWindowAddition = true
        attachedParent.addSubview(child)
        precondition(windowEvents.values == ["willSuperview", "didAdd", "didSuperview", "willWindow", "didWindow"])
        precondition(child.window === window)
        print("ATTACHED SUBVIEW CALLBACK ORDER AND WINDOW AVAILABILITY PASS")
        child.verifyAttachedParent = false
        child.verifyWindowAddition = false
        withExtendedLifetime((window, attachedParent, child)) {}
    }
}
