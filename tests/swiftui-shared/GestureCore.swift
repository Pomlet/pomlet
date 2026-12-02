import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private final class Name: Hashable {
    static func == (lhs: Name, rhs: Name) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("GESTURE CORE ENTER\n", stderr)
        fflush(stderr)
        let modernLocal = DragGesture()
        let modernGlobal = DragGesture(minimumDistance: 11, coordinateSpace: .global)
        let modernNamed = DragGesture(minimumDistance: 13, coordinateSpace: .named("modern"))
        precondition(modernLocal.minimumDistance == 10 && modernLocal.coordinateSpace.isLocal)
        precondition(modernGlobal.minimumDistance == 11 && modernGlobal.coordinateSpace.isGlobal)
        precondition(modernNamed.minimumDistance == 13 && modernNamed.coordinateSpace == .named("modern"))
        func space<C: CoordinateSpaceProtocol>(_ value: C) -> CoordinateSpace { value.coordinateSpace }
        precondition(space(LocalCoordinateSpace()).isLocal && space(GlobalCoordinateSpace()).isGlobal)
        precondition(space(NamedCoordinateSpace.named("modern")) == .named("modern"))
        let plain = DragGesture(minimumDistance: 12, coordinateSpace: CoordinateSpace.local)
        precondition(plain.minimumDistance == 12 && plain.coordinateSpace.isLocal)
        let defaults = DragGesture(coordinateSpace: CoordinateSpace.global)
        precondition(defaults.minimumDistance == 10 && defaults.coordinateSpace.isGlobal)
        precondition(GestureMask.none.rawValue == 0 && GestureMask.all.rawValue == 3)
        precondition(GestureMask.gesture.union(.subviews) == .all)
        func valueType<G: Gesture>(_: G.Type) -> Any.Type { G.Value.self }
        func bodyType<G: Gesture>(_: G.Type) -> Any.Type { G.Body.self }
        precondition(valueType(DragGesture.self) == DragGesture.Value.self)
        precondition(bodyType(DragGesture.self) == Never.self)
        weak var weakName: Name?
        autoreleasepool {
            let name = Name()
            weakName = name
            let gesture = DragGesture(minimumDistance: 4, coordinateSpace: .named(AnyHashable(name)))
            let copies = [gesture, gesture]
            precondition(copies.allSatisfy { $0.minimumDistance == 4 && $0.coordinateSpace == .named(AnyHashable(name)) })
        }
        precondition(weakName == nil)
        fputs("PASS SDK Gesture Value/Body witnesses, Drag constructors/defaults, mask and named-space copy ownership; event dispatch/predictions pending\n", stderr)
        fflush(stderr)
    }
}
