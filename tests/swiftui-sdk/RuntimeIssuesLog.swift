// Build with -O so SDK Environment.wrappedValue emits its runtime logging path.
import SwiftUI
import Foundation
import os

private final class Token {}

private struct Capture {
    @Environment(\.colorScheme) var color
    @Environment(\.accessibilityReduceMotion) var reduce
    let token: Token

    @inline(never) func read() -> Bool {
        let copy = self
        return copy.reduce
    }
}

private func make(_ token: Token) -> () -> Bool {
    let capture = Capture(token: token)
    return { capture.read() }
}

@main private struct Main {
    static func main() {
        weak var released: Token?
        var callback: (() -> Bool)?
        autoreleasepool {
            let token = Token()
            released = token
            callback = make(token)
        }

        precondition(released != nil)
        for _ in 0..<500 {
            precondition(callback!() == false)
        }

        precondition(OSLogType.fault.rawValue == 0x11)

        callback = nil
        precondition(released == nil)
        print("RUNTIME ISSUES LOG SDK OPTIMIZED ENVIRONMENT CAPTURE ARC PASS")
    }
}
