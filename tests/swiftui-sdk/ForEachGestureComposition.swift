import AppKit
import SwiftUI

final class Owner {
    var callbacks = 0
}
@MainActor func composed(_ owner: Owner) -> some View {
    ForEach(0..<8, id: \.self) { [owner] index in
        _ = owner
        return Text(verbatim: "row \(index)")
    }
    .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 10, pressing: nil, perform: { [owner] in
        owner.callbacks += 1
    })
    .simultaneousGesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onEnded { [owner] _ in
        owner.callbacks += 1
    })
}
@MainActor func exercise() {
    weak var released: Owner?
    autoreleasepool {
        let owner = Owner()
        released = owner
        let content = composed(owner)
        let copies = [content,content]
        let host = NSHostingController(rootView: copies[1])
        host.view.layoutSubtreeIfNeeded()
        precondition(owner.callbacks == 0, "mount must not fabricate gesture callbacks")
        precondition(released === owner)
        fputs("FOREACH GESTURE MOUNT PASS\n",stderr)
    }
    precondition(released == nil, "composed gesture closure cleanup")
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("FOREACH GESTURE ENTER\n",stderr)
        exercise()
        fputs("FOREACH GESTURE PASS\n",stderr)
        fflush(stderr)
    }
}
