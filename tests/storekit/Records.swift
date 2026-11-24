import Foundation
import Dispatch

// Unsigned private fixtures verify owned value semantics, never catalog or entitlement output.
private final class Operation: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    func finish() { lock.lock(); calls += 1; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return calls }
}

@main private struct Main {
    static func main() {
        fputs("STOREKIT RECORDS ENTER\n", stderr)
        fflush(stderr)
        let operation = Operation()
        let date = Date(timeIntervalSince1970: 123)
        let offer = Transaction.Offer(id: "unsigned-fixture", type: .promotional)
        let record = TransactionRecord(backing: .dictionary(["id": .bigInt(42), "product": .string("unsigned-fixture")]), json: Data([123,125]), id: 42, originalID: 21, productID: "unsigned-fixture", appBundleID: "example.invalid", subscriptionGroupID: "test-group", purchaseDate: date, expirationDate: Date(timeIntervalSince1970: 456), revocationDate: nil, environment: .xcode, offer: offer, finish: { operation.finish() })
        let transaction = Transaction(record: record)
        let copies = [transaction, transaction]
        precondition(Set(copies).count == 1 && copies[0].id == 42 && copies[1].originalID == 21)
        precondition(copies[0].productID == "unsigned-fixture" && copies[0].appBundleID == "example.invalid")
        precondition(copies[0].subscriptionGroupID == "test-group" && copies[0].purchaseDate == date)
        precondition(copies[0].expirationDate == Date(timeIntervalSince1970: 456) && copies[0].revocationDate == nil)
        precondition(copies[0].environment == .xcode && copies[0].offer?.id == "unsigned-fixture")
        precondition(copies[0].offerType == .promotional && copies[0].jsonRepresentation == Data([123,125]))
        let unverified = VerificationResult<Transaction>.unverified(copies[1], .invalidSignature)
        precondition(unverified.unsafePayloadValue == copies[0])
        do { _ = try unverified.payloadValue; fatalError("unsigned transaction treated as verified") }
        catch VerificationResult<Transaction>.VerificationError.invalidSignature {}
        catch { fatalError("wrong unsigned fixture failure") }
        let finished = DispatchSemaphore(value: 0)
        Task.detached { await transaction.finish(); finished.signal() }
        precondition(finished.wait(timeout: .now() + 5) == .success && operation.count == 1)
        let app = AppTransaction(record: AppTransactionRecord(backing: .dictionary(["fixture": .bool(true)]), json: Data([123,125]), environment: .sandbox))
        precondition(Set([app,app]).count == 1 && app.environment == .sandbox && app.jsonRepresentation == Data([123,125]))
        let storefront = Storefront(countryCode: "ZZZ", id: "unsigned-fixture")
        precondition(storefront.countryCode == "ZZZ" && storefront.id == "unsigned-fixture")
        fputs("PASS StoreKit Records typed private storage/copies/getters and delegated backend finish operation\n", stderr)
        fflush(stderr)
    }
}
