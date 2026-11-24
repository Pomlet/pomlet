import AppKit
import SwiftUI

@MainActor private final class Counts {
    var first = 0
    var second = 0
}

@MainActor private func content(_ kind: Int, counts: Counts, updated: Bool) -> AnyView {
    let button = Button(action: {
        if updated { counts.second += 1 }
        else { counts.first += 1 }
    }) { Text("Owned mouse control") }
        .frame(width: 100, height: 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

    switch kind {
    case 0:
        return AnyView(button)
    case 1:
        return AnyView(GeometryReader { _ in button })
    default:
        return AnyView(ScrollView(.vertical) {
            GeometryReader { _ in button }
                .frame(width: 200, height: 120)
        })
    }
}

@MainActor private var clickEventNumber = 1000

@MainActor private func mouse(_ kind: NSEvent.EventType, window: NSWindow, point: CGPoint,
    number: Int, timestamp: TimeInterval) -> NSEvent {
    NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [],
        timestamp: timestamp, windowNumber: window.windowNumber,
        context: nil, eventNumber: number, clickCount: 1, pressure: 0)!
}

@MainActor private func click(window: NSWindow, host: NSView, point: CGPoint) {
    let inWindow = host.convert(point, to: nil)
    clickEventNumber += 1
    let number = clickEventNumber
    let timestamp = ProcessInfo.processInfo.systemUptime
    let up = mouse(.leftMouseUp, window: window, point: inWindow, number: number, timestamp: timestamp)
    NSApplication.shared.postEvent(up, atStart: true)
    window.sendEvent(mouse(.leftMouseDown, window: window, point: inWindow, number: number, timestamp: timestamp))

    // NSControl tracking consumes its release synchronously. Gesture-based
    // controls may instead return and leave it queued for normal dispatch.
    if let remaining = NSApplication.shared.nextEvent(matching: .leftMouseUp,
        until: Date(), inMode: .eventTracking, dequeue: true) {
        // Native postEvent may copy events, and an unshown window need not
        // resolve through event.window. Validate this click's recorded fields.
        let location = remaining.locationInWindow
        let expectedLocation = up.locationInWindow
        let matches = remaining.eventNumber == number && up.eventNumber == number &&
            remaining.timestamp == up.timestamp && remaining.type.rawValue == up.type.rawValue &&
            remaining.windowNumber == up.windowNumber &&
            Double(location.x) == Double(expectedLocation.x) && Double(location.y) == Double(expectedLocation.y)
        if !matches {
            print("BUTTON MOUSE ROUTE RELEASE expected number=\(up.eventNumber) time=\(up.timestamp) type=\(up.type.rawValue) window=\(up.windowNumber) x=\(Double(expectedLocation.x)) y=\(Double(expectedLocation.y))")
            print("BUTTON MOUSE ROUTE RELEASE actual number=\(remaining.eventNumber) time=\(remaining.timestamp) type=\(remaining.type.rawValue) window=\(remaining.windowNumber) x=\(Double(location.x)) y=\(Double(location.y))")
            fflush(nil)
        }
        precondition(matches, "remaining release must match this owned click")
        window.sendEvent(remaining)
    }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
}

@main private struct ButtonMouseRoute {
    @MainActor static func main() {
        print("BUTTON MOUSE ROUTE ENTER")
        fflush(nil)
        _ = NSApplication.shared
        DispatchQueue.global().asyncAfter(deadline: .now() + 25) {
            print("BUTTON MOUSE ROUTE WATCHDOG timeout")
            fflush(nil)
            _exit(2)
        }

        for kind in 0...2 {
            autoreleasepool {
                print("BUTTON MOUSE ROUTE case=\(kind) setup")
                fflush(nil)
                let counts = Counts()
                let controller = NSHostingController(rootView: content(kind, counts: counts, updated: false))
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                    styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentViewController = controller
                let host = controller.view
                // Installing a controller may use its initial zero-sized view.
                // Establish our explicit offscreen test geometry afterwards.
                window.setFrame(NSRect(x: 0, y: 0, width: 200, height: 120), display: false)
                host.frame = CGRect(x: 0, y: 0, width: 200, height: 120)
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
                precondition(!window.isVisible)

                print("BUTTON MOUSE ROUTE case=\(kind) center")
                fflush(nil)
                click(window: window, host: host, point: CGPoint(x: 100, y: 60))
                precondition(counts.first == 1 && counts.second == 0, "center mouse route must invoke action once")
                print("BUTTON MOUSE ROUTE case=\(kind) outside")
                fflush(nil)
                click(window: window, host: host, point: CGPoint(x: 1, y: 1))
                precondition(counts.first == 1 && counts.second == 0, "outside button must not invoke action")

                print("BUTTON MOUSE ROUTE case=\(kind) update")
                fflush(nil)
                controller.rootView = content(kind, counts: counts, updated: true)
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
                click(window: window, host: host, point: CGPoint(x: 100, y: 60))
                precondition(counts.first == 1 && counts.second == 1, "updated closure must receive mouse route")
                precondition(!window.isVisible)
                window.close()
                print("BUTTON MOUSE ROUTE case=\(kind) PASS center outside update hidden")
            }
        }
        print("BUTTON MOUSE ROUTE SDK PASS direct geometry scroll real-window-events")
    }
}
