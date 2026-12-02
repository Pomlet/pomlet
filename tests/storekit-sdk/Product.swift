import Foundation
import StoreKit

private final class Owner: @unchecked Sendable {}
private final class PayloadError: Error, @unchecked Sendable {
    let owner: Owner
    init(_ owner: Owner) { self.owner = owner }
}
private struct Identifiers: Collection, Sendable {
    let owner: Owner
    let values: [String]
    var startIndex: Int { values.startIndex }
    var endIndex: Int { values.endIndex }
    subscript(index: Int) -> String { values[index] }
    func index(after index: Int) -> Int { values.index(after: index) }
}
private func requireConformances<T: Identifiable & Hashable & CustomDebugStringConvertible & Sendable>(_ type: T.Type) {}

@main private struct Main {
    @MainActor static func main() async {
        requireConformances(Product.self)
        print("Product SDK metadata", MemoryLayout<Product>.size, MemoryLayout<Product>.stride, MemoryLayout<Product>.alignment)
        precondition(MemoryLayout<Product>.size > 0 && MemoryLayout<Product>.alignment > 0)
        let absent: Product? = nil
        let optionalCopies = [absent, absent]
        precondition(optionalCopies.allSatisfy { $0 == nil })
        let products: [Product] = []
        let copies = [products, products]
        precondition(copies[0].isEmpty && copies[1].isEmpty)
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let payload = PayloadError(owner)
            let error = StoreKitError.systemError(payload)
            let errorCopies = [error, error]
            for copy in errorCopies {
                guard case .systemError(let underlying) = copy else { preconditionFailure("lost system error payload") }
                precondition((underlying as? PayloadError) === payload)
            }
            do { throw errorCopies[0] }
            catch StoreKitError.systemError(let underlying) {
                precondition((underlying as? PayloadError) === payload)
            }
            catch { preconditionFailure("wrong error") }
            precondition(released != nil)
        }
        precondition(released == nil, "copied error payload releases its owner")
        // SDK target is macOS 14; availability checking is disabled because the
        // native oracle runs on a newer OS and Darling implements this case.
        let unsupported = StoreKitError.unsupported
        let errors = [unsupported, unsupported]
        guard case .unsupported = errors[1] else { preconditionFailure("wrong unsupported case") }
        #if POMLET_DARLING
        weak var queryOwner: Owner?
        func query() async {
            let owner = Owner()
            queryOwner = owner
            let identifiers = Identifiers(owner: owner, values: ["pomlet.unsupported.product"])
            let task = Task.detached { [identifiers] in
                do {
                    _ = try await Product.products(for: identifiers)
                    return false
                } catch StoreKitError.unsupported {
                    return true
                } catch {
                    return false
                }
            }
            let reportedUnsupported = await task.value
            precondition(reportedUnsupported, "product lookup must explicitly report unsupported")
            precondition(queryOwner != nil)
        }
        await query()
        await Task.yield()
        precondition(queryOwner == nil, "async generic lookup releases its captured collection owner")
        print("Product SDK detached custom Collection async unsupported and capture ARC: PASS")
        #else
        let query: (Identifiers) async throws -> [Product] = Product.products(for:)
        print("Product SDK async query signature", String(reflecting: type(of: query)), "not invoked on native Mac")
        #endif
        print("Product SDK metadata, conformances, optional/array copies, error payload ARC and unsupported case: PASS")
    }
}
