import Foundation
import Dispatch
private final class Owner {}
private struct OwnedError: Error { let owner: Owner }
private struct Identifiers: Collection, @unchecked Sendable {
    let values: [String]
    let owner: Owner
    var startIndex: Int { values.startIndex }
    var endIndex: Int { values.endIndex }
    func index(after index: Int) -> Int { values.index(after: index) }
    subscript(index: Int) -> String { values[index] }
}
@main private struct Main {
    static func main() {
        let metadata = unsafeBitCast(Product.self, to: UnsafeRawPointer.self)
        precondition(metadata.load(as: UInt.self) == 0x200)
        let empty: [Product] = []
        let copies = [empty, empty]
        precondition(copies.allSatisfy { $0.isEmpty })
        let absent: Product? = nil
        precondition(absent == nil)
        let record = CatalogRecord(backing: .dictionary(["id": .string("fixture"), "price": .number(3)]), json: Data([123,125]), id: "fixture", type: .consumable, displayName: "Fixture", description: "Owned copy fixture", price: Decimal(3), displayPrice: "3", isFamilyShareable: false)
        let product = Product(record: record)
        let products = [product, product]
        precondition(products[0] == products[1] && Set(products).count == 1)
        precondition(products[0].id == "fixture" && products[1].displayName == "Fixture")
        precondition(products[0].price == Decimal(3) && products[1].jsonRepresentation == Data([123,125]))
        precondition(Product.ProductType.nonConsumable.rawValue == "Non-Consumable")
        weak var errorOwner: Owner?
        autoreleasepool {
            let owner = Owner()
            errorOwner = owner
            let error = StoreKitError.systemError(OwnedError(owner: owner))
            let copies = [error,error]
            do { throw copies[1] }
            catch StoreKitError.systemError(let underlying) { precondition((underlying as! OwnedError).owner === owner) }
            catch { fatalError("wrong payload") }
        }
        precondition(errorOwner == nil)
        weak var released: Owner?
        let finished = DispatchSemaphore(value: 0)
        do {
            let owner = Owner()
            released = owner
            let identifiers = Identifiers(values: ["example.invalid.fixture"], owner: owner)
            Task.detached {
                do { _ = try await Product.products(for: identifiers); fatalError("fabricated catalog success") }
                catch StoreKitError.unsupported { fputs("PRODUCT ASYNC UNSUPPORTED CAUGHT\n", stderr) }
                catch { fatalError("wrong catalog error: \(error)") }
                finished.signal()
            }
        }
        precondition(finished.wait(timeout: .now() + 5) == .success)
        for _ in 0..<100 where released != nil { Thread.sleep(forTimeInterval: 0.001) }
        precondition(released == nil)
        fputs("StoreKit Product owned PASS typed metadata copies equality error payload async failure catch ARC\n", stderr)
    }
}
