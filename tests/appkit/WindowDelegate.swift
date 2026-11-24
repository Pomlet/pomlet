import AppKit

final class Counts {
    var approvals = 0
    var closes = 0
    var allowsClose = false
}

final class Delegate: NSObject, NSWindowDelegate {
    let counts: Counts

    init(_ counts: Counts) {
        self.counts = counts
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        counts.approvals += 1
        return counts.allowsClose
    }

    func windowWillClose(_ notification: Notification) {
        counts.closes += 1
    }
}

func makeWindow() -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 64, height: 64),
                          styleMask: [.titled, .closable], backing: .buffered,
                          defer: true)
    window.isReleasedWhenClosed = false
    return window
}

@main struct Main {
    static func main() {
        _ = NSApplication.shared
        fputs("WINDOW DELEGATE ENTER\n", stderr)

        let window = makeWindow()
        weak var expired: Delegate?
        autoreleasepool {
            let delegate = Delegate(Counts())
            expired = delegate
            window.delegate = delegate
            precondition(window.delegate === delegate)
        }
        precondition(expired == nil)
        autoreleasepool {
            precondition(window.delegate == nil, "NSWindow.delegate must zero after deallocation")
            window.performClose(nil)
            window.perform(#selector(NSWindow.performClose(_:)), with: nil, afterDelay: 0)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        fputs("WEAK CLOSE PASS\n", stderr)

        let first = Counts()
        let second = Counts()
        let firstDelegate = Delegate(first)
        let secondDelegate = Delegate(second)
        let policyWindow = makeWindow()
        policyWindow.delegate = firstDelegate
        policyWindow.performClose(nil)
        precondition(first.approvals == 1 && first.closes == 0)

        policyWindow.delegate = secondDelegate
        second.allowsClose = true
        policyWindow.performClose(nil)
        precondition(second.approvals == 1 && second.closes == 1)
        precondition(first.closes == 0)

        policyWindow.delegate = nil
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: policyWindow)
        precondition(second.closes == 1)
        fputs("DELEGATE POLICY PASS\n", stderr)

        weak var retired: NSWindow?
        autoreleasepool {
            let temporary = makeWindow()
            retired = temporary
            temporary.delegate = firstDelegate
            temporary.close()
        }
        autoreleasepool {
            _ = NSApplication.shared.nextEvent(matching: .any, until: Date(),
                                               inMode: .default, dequeue: true)
        }
        precondition(retired == nil)
        withExtendedLifetime(firstDelegate) {}
        fputs("WINDOW DELEGATE PASS\n", stderr)
    }
}
