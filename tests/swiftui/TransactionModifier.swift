@testable import SwiftUI
import AppKit
@main struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        // Apps' associated-type witnesses name the modifier by its descriptor; demangling needs a real type.
        precondition(_typeByName("7SwiftUI20_TransactionModifierV") == _TransactionModifier.self)
        precondition(_typeByName("7SwiftUI15ModifiedContentVyAA5ColorVAA20_TransactionModifierVG")
            == ModifiedContent<Color, _TransactionModifier>.self)
        let host = NSHostingController(rootView: Color.blue.transaction { $0 = Transaction() })
        precondition(type(of: host.rootView) == ModifiedContent<Color, _TransactionModifier>.self)
        let child = host.view.subviews.first
        host.rootView = Color.red.transaction { _ in }
        precondition(child != nil && host.view.subviews.first === child)
        print("_TransactionModifier metadata and transparent hosting: PASS")
    }
}
