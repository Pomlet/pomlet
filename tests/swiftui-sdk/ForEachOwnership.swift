import AppKit
import SwiftUI

final class Owner {
    var visited: [Int] = []
}
struct Item: Identifiable {
    let id: Int
}
@MainActor func exercise() {
    weak var released: Owner?
    autoreleasepool {
        let owner = Owner()
        released = owner
        let rows = ForEach(2..<5, id: \.self) { [owner] index in
            owner.visited.append(index)
            return Text(verbatim: "row \(index)")
        }
        let copies = [rows, rows]
        precondition(Array(copies[0].data) == [2,3,4])
        _ = copies[0].content(2)
        _ = copies[1].content(4)
        precondition(owner.visited == [2,4])
        let implicit = ForEach(0..<2) { [owner] index in
            owner.visited.append(index)
            return Text(verbatim: "implicit")
        }
        let implicitCopies = [implicit, implicit]
        _ = implicitCopies[1].content(1)
        let identified = ForEach([Item(id:7),Item(id:8)]) { [owner] item in
            owner.visited.append(item.id)
            return Text(verbatim: "identified")
        }
        let identifiedCopies = [identified,identified]
        _ = identifiedCopies[0].content(Item(id:8))
        precondition(owner.visited == [2,4,1,8])
        precondition(released === owner)
    }
    precondition(released == nil, "ForEach closure ownership cleanup")
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("FOREACH OWNERSHIP ENTER\n",stderr)
        exercise()
        fputs("FOREACH OWNERSHIP PASS\n",stderr)
        fflush(stderr)
    }
}
