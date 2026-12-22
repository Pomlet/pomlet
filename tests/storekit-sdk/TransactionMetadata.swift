import StoreKit

// Applications ask for Optional<Transaction> metadata before receiving any transaction.
// A C alias that returns nil cannot supply the resilient Swift type metadata.
@inline(never)
private func verifyOptionalMetadata<Value>(_ type: Value.Type) {
    let value: Value? = nil
    precondition(value == nil)
    precondition(MemoryLayout<Value?>.stride >= MemoryLayout<Value>.size)
    precondition(!String(reflecting: Value?.self).isEmpty)
}

@main
private struct Main {
    static func main() {
        verifyOptionalMetadata(Transaction.self)
        verifyOptionalMetadata(AppTransaction.self)
        print("PASS StoreKit Transaction and AppTransaction optional metadata")
    }
}
