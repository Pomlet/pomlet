import Darwin
#if !ORIEL_EMBEDDED
import Combine
#endif

final class StoredOwner {}
final class Model: ObservableObject {
    @Published var value: Int = 4
}

@main struct PreservedLayout {
    static func main() {
        print("PUBLISHED LAYOUT", MemoryLayout<Published<Int>>.size, MemoryLayout<Published<Int>>.stride,
              MemoryLayout<Published<String>>.size, MemoryLayout<Published<String>>.stride,
              MemoryLayout<Published<Int>.Publisher>.size)
        precondition(MemoryLayout<Published<Int>>.size == 9 && MemoryLayout<Published<Int>>.stride == 16)
        precondition(MemoryLayout<Published<String>>.size == 17 && MemoryLayout<Published<String>>.stride == 24)
        precondition(MemoryLayout<Published<Int>.Publisher>.size == 8)
        var scalar = Published(wrappedValue: 5)
        precondition(scalar.wrappedValue == 5)
        scalar.wrappedValue = 8
        precondition(scalar.wrappedValue == 8)
        var initial = Published(initialValue: "hello")
        initial.wrappedValue = "world"
        precondition(initial.wrappedValue == "world")
        weak var released: StoredOwner?
        do {
            let owner = StoredOwner()
            released = owner
            let first = Published(wrappedValue: owner)
            let copy = first
            precondition(copy.wrappedValue === owner)
            precondition(released != nil)
        }
        precondition(released == nil, "published value ownership")
        let model = Model()
        precondition(model.value == 4)
        model.value = 9
        precondition(model.value == 9)
        precondition(type(of: model.objectWillChange) == ObservableObjectPublisher.self)
        fputs("COMBINE PRESERVED LAYOUT PASS\n", stderr)
    }
}
