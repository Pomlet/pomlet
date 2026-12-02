import Foundation
import StoreKit
import Dispatch

private final class Owner: Hashable {
    static func == (lhs: Owner, rhs: Owner) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

private func verifyValues() {
    precondition(MemoryLayout<VerificationResult<Int>>.size == 10)
    precondition(MemoryLayout<VerificationResult<Int>>.stride == 16)
    precondition(MemoryLayout<VerificationResult<Int>.VerificationError>.size == 1)
    let errors: [VerificationResult<Int>.VerificationError] = [.revokedCertificate, .invalidCertificateChain, .invalidDeviceVerification, .invalidEncoding, .invalidSignature, .missingRequiredProperties]
    for (index, error) in errors.enumerated() {
        var value = error
        withUnsafeBytes(of: &value) { precondition($0[0] == UInt8(index)) }
        precondition(error.errorDescription != nil && error.failureReason != nil)
        let unverified = VerificationResult<Int>.unverified(42, error)
        precondition(unverified.unsafePayloadValue == 42)
        do { _ = try unverified.payloadValue; fatalError("unverified value accepted") }
        catch let caught as VerificationResult<Int>.VerificationError { precondition(caught == error) }
        catch { fatalError("wrong verification error: \(error)") }
    }
    precondition(errors[0].recoverySuggestion == "Try again." && errors[1].recoverySuggestion == nil)
    let verified = VerificationResult<Int>.verified(42)
    precondition(try! verified.payloadValue == 42)
    precondition(verified == .verified(42) && verified != .unverified(42, .invalidSignature))
    precondition(Set([verified, .verified(42), .unverified(42, .invalidSignature)]).count == 2)
    weak var released: Owner?
    do {
        let owner = Owner()
        released = owner
        let values: [VerificationResult<Owner>] = [.verified(owner), .unverified(owner, .invalidSignature)]
        let copies = values + values
        precondition(copies[2].unsafePayloadValue === owner && copies[3].unsafePayloadValue === owner)
        precondition(Set(copies).count == 2)
        do { _ = try copies[3].payloadValue; fatalError("unverified object accepted") }
        catch VerificationResult<Owner>.VerificationError.invalidSignature {}
        catch { fatalError("wrong object verification error") }
    }
    precondition(released == nil)
    precondition(AppStore.Environment.production.rawValue == "Production")
    precondition(AppStore.Environment.sandbox.rawValue == "Sandbox")
    precondition(AppStore.Environment.xcode.rawValue == "Xcode")
    precondition(AppStore.Environment(rawValue: "custom").rawValue == "custom")
    precondition(Set([AppStore.Environment.production, .sandbox, .production]).count == 2)
    precondition(Transaction.OfferType.introductory.rawValue == 1 && Transaction.OfferType.promotional.rawValue == 2 && Transaction.OfferType.code.rawValue == 3)
}

private func verifyUnavailableBackend() async {
    precondition(!AppStore.canMakePayments)
    do { try await AppStore.sync(); fatalError("fabricated sync success") }
    catch StoreKitError.unsupported {}
    catch { fatalError("wrong sync failure: \(error)") }
    do { _ = try await AppTransaction.shared; fatalError("fabricated signed app transaction") }
    catch StoreKitError.unsupported {}
    catch { fatalError("wrong app transaction failure: \(error)") }
    let storefront = await Storefront.current
    precondition(storefront == nil)
    for sequence in [Transaction.all, Transaction.currentEntitlements, Transaction.unfinished, Transaction.updates] {
        var iterator = sequence.makeAsyncIterator()
        let first = await iterator.next()
        let second = await iterator.next()
        precondition(first == nil && second == nil)
    }
    let cancelled = Task {
        var iterator = Transaction.updates.makeAsyncIterator()
        return await iterator.next() == nil
    }
    cancelled.cancel()
    let ended = await cancelled.value
    precondition(ended)
}

@main private struct Main {
    static func main() {
        fputs("STOREKIT CORE ENTER\n", stderr)
        fflush(stderr)
        verifyValues()
        #if POMLET_DARLING
        let finished = DispatchSemaphore(value: 0)
        Task.detached {
            await verifyUnavailableBackend()
            finished.signal()
        }
        precondition(finished.wait(timeout: .now() + 5) == .success)
        #endif
        #if POMLET_DARLING
        fputs("PASS StoreKit Core frozen verification cases/ownership/error ARC, raw values and real async unsupported/empty streams\n", stderr)
        #else
        fputs("PASS StoreKit Core native frozen verification cases/ownership/error ARC and raw values\n", stderr)
        #endif
        fflush(stderr)
    }
}
