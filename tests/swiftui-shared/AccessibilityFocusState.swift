import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

final class Owner: Hashable {
    static func == (a: Owner,b: Owner)->Bool { a === b }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

struct FocusBody: View {
    @AccessibilityFocusState var focused: Bool
    var body: some View { Text(verbatim:"focus body") }
}
func bodyType<T: View>(_ type:T.Type)->Any.Type { T.Body.self }

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("ACCESSIBILITY FOCUS ENTER\n",stderr)
        precondition(MemoryLayout<AccessibilityTechnologies>.size == 2 && MemoryLayout<AccessibilityTechnologies>.alignment == 2)
        precondition(MemoryLayout<AccessibilityFocusState<Bool>>.size == 17 && MemoryLayout<AccessibilityFocusState<Bool>>.stride == 24)
        precondition(MemoryLayout<AccessibilityFocusState<String?>>.size == 48)
        precondition(MemoryLayout<AccessibilityFocusState<Bool>.Binding>.size == 17)
        let state = AccessibilityFocusState<Bool>()
        precondition(!state.wrappedValue)
        state.wrappedValue = true
        precondition(!state.wrappedValue, "unmounted direct setter")
        state.projectedValue.wrappedValue = true
        precondition(!state.projectedValue.wrappedValue, "unmounted projected setter")
        let optional = AccessibilityFocusState<String?>()
        optional.wrappedValue = "ignored"
        precondition(optional.wrappedValue == nil)
        let both: AccessibilityTechnologies = [.voiceOver,.switchControl]
        let filtered = AccessibilityFocusState<Bool>(for:both)
        precondition(filtered.technologies == both)
        precondition(Mirror(reflecting:filtered).children.map(\.label) == ["technologies","value","location","resetValue"])
        let sets:[AccessibilityTechnologies] = [[],.voiceOver,.switchControl,both]
        for (initialBits,initial) in sets.enumerated() {
            for (memberBits,member) in sets.enumerated() {
                var inserted=initial,removed=initial,updated=initial
                let insertion=inserted.insert(member)
                precondition(inserted == sets[initialBits | memberBits])
                precondition(insertion.memberAfterInsert == inserted && insertion.inserted == ((initialBits & memberBits) != memberBits))
                let removal=removed.remove(member)
                precondition(removed == sets[initialBits & ~memberBits] && removal == removed)
                let update=updated.update(with:member)
                precondition(updated == sets[initialBits & memberBits])
                precondition(update == (updated.isEmpty ? nil : updated))
                precondition(initial.union(member) == sets[initialBits | memberBits])
                precondition(initial.intersection(member) == sets[initialBits & memberBits])
                precondition(initial.symmetricDifference(member) == sets[initialBits ^ memberBits])
            }
        }
        fputs("ACCESSIBILITY LAYOUT SETS UNMOUNTED PASS\n",stderr)
        weak var released:Owner?
        autoreleasepool {
            let owner=Owner()
            released=owner
            var value=AccessibilityFocusState<Owner?>()
            value.value=owner
            value.resetValue=owner
            let copies=[value,value]
            precondition(copies[0].wrappedValue === owner && copies[1].resetValue === owner)
            precondition(copies[0].projectedValue.wrappedValue === owner)
        }
        precondition(released == nil,"frozen value/reset ownership")
        fputs("ACCESSIBILITY OWNERSHIP PASS\n",stderr)
        precondition(bodyType(FocusBody.self) != Never.self)
        let host=NSHostingController(rootView:FocusBody())
        host.view.layoutSubtreeIfNeeded()
        fputs("ACCESSIBILITY FOCUS PASS\n",stderr)
        fflush(stderr)
    }
}
