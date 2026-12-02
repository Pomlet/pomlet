#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
import AppKit

final class PaddingOwner { var calls = 0 }

func checkStoredPadding<T: View>(_ view: T, edges: Edge.Set, length: CGFloat?) {
    let layout = Mirror(reflecting: view).children.first { $0.label == "modifier" }!.value as! _PaddingLayout
    precondition(layout.edges.rawValue == edges.rawValue)
    if let length {
        precondition(layout.insets != nil)
        precondition(layout.insets!.top == length && layout.insets!.leading == length && layout.insets!.bottom == length && layout.insets!.trailing == length)
    } else {
        precondition(layout.insets == nil,"default padding preserves nil instead of choosing geometry")
    }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("PADDING ENTER\n",stderr)
        checkStoredPadding(Text(verbatim: "default").padding(),edges: .all,length: nil)
        checkStoredPadding(Text(verbatim: "nil").padding(.top,nil),edges: .top,length: nil)
        checkStoredPadding(Text(verbatim: "scalar").padding(5),edges: .all,length: 5)
        checkStoredPadding(Text(verbatim: "edges").padding(.leading,7),edges: .leading,length: 7)
        let explicit = Text(verbatim: "explicit").padding(EdgeInsets(top: 1,leading: 2,bottom: 3,trailing: 4))
        let layout = Mirror(reflecting: explicit).children.first { $0.label == "modifier" }!.value as! _PaddingLayout
        precondition(layout.edges.rawValue == Edge.Set.all.rawValue)
        precondition(layout.insets!.top == 1 && layout.insets!.leading == 2 && layout.insets!.bottom == 3 && layout.insets!.trailing == 4)
        weak var released: PaddingOwner?
        autoreleasepool {
            func makeContent(_ length: CGFloat) -> some View {
                let owner = PaddingOwner()
                released = owner
                return Text(verbatim: "padded child").onChange(of: 0,initial: true) { [owner] in owner.calls += 1 }.padding(.all,length)
            }
            let padded = makeContent(4)
            precondition(released != nil,"padding preserves captured child ownership")
            let copies = [padded,padded]
            let host = NSHostingController(rootView: copies[1])
            let native = host.view
            native.layoutSubtreeIfNeeded()
            native.displayIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            precondition(released!.calls == 1,"copied child action remains valid")
            host.rootView = padded
            native.layoutSubtreeIfNeeded()
            precondition(host.view === native && released!.calls == 1)
            fputs("PADDING MOUNT PASS\n",stderr)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil,"padding capture cleanup")
        fputs("PADDING PASS\n",stderr)
        fflush(stderr)
    }
}
