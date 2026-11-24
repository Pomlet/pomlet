import Foundation

public enum StoreKitError: Error, Sendable {
    case unknown
    case userCancelled
    case networkError(URLError)
    case systemError(any Error)
    case notAvailableInStorefront
    case notEntitled
    case unsupported
}

// This is an owned catalog record. No record is synthesized by catalog lookup.
private struct CatalogRecord: Sendable {
    let backing: BackingValue
    let json: Data
    let id: String
    let type: Product.ProductType
    let displayName: String
    let description: String
    let price: Decimal
    let displayPrice: String
    let isFamilyShareable: Bool
}

// Match the SDK's structural backing equality rather than equating only IDs.
private enum BackingValue: Hashable, Sendable {
    case string(String)
    case number(Double)
    case bigInt(Int64)
    case bool(Bool)
    case array([BackingValue])
    case dictionary([String: BackingValue])
    case `nil`
}

public struct Product: Identifiable, Hashable, CustomDebugStringConvertible, Sendable {
    public struct ProductType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let consumable = Self(rawValue: "Consumable")
        public static let nonConsumable = Self(rawValue: "Non-Consumable")
        public static let nonRenewable = Self(rawValue: "Non-Renewing Subscription")
        public static let autoRenewable = Self(rawValue: "Auto-Renewable Subscription")
    }

    private let record: CatalogRecord
    private init(record: CatalogRecord) { self.record = record }

    public var id: String { record.id }
    public var type: ProductType { record.type }
    public var displayName: String { record.displayName }
    public var description: String { record.description }
    public var price: Decimal { record.price }
    public var displayPrice: String { record.displayPrice }
    public var isFamilyShareable: Bool { record.isFamilyShareable }
    public var jsonRepresentation: Data { record.json }
    public var debugDescription: String { String(describing: record.backing) }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.record.backing == rhs.record.backing }
    public func hash(into hasher: inout Hasher) { hasher.combine(record.backing) }

    public static func products<Identifiers: Collection>(for identifiers: Identifiers) async throws -> [Product] where Identifiers.Element == String {
        // There is no StoreKit catalog service in this runtime. Throw through
        // Swift's real async/error ABI instead of manufacturing catalog results.
        throw StoreKitError.unsupported
    }
}

@frozen public enum VerificationResult<SignedType> {
    case unverified(SignedType, VerificationError)
    case verified(SignedType)

    public enum VerificationError: Error, Hashable, LocalizedError {
        case revokedCertificate
        case invalidCertificateChain
        case invalidDeviceVerification
        case invalidEncoding
        case invalidSignature
        case missingRequiredProperties

        public var errorDescription: String? {
            switch self {
            case .revokedCertificate: return "Certificate Revoked"
            case .invalidCertificateChain: return "Certificate Chain Invalid"
            case .invalidDeviceVerification: return "Information Invalid for Device"
            case .invalidEncoding: return "Unable to Read Information"
            case .invalidSignature: return "Information Invalid"
            case .missingRequiredProperties: return "Required Properties Missing"
            }
        }

        public var failureReason: String? {
            switch self {
            case .revokedCertificate: return "This information is signed with a revoked certificate."
            case .invalidCertificateChain: return "The certificate used to sign this information is invalid."
            case .invalidDeviceVerification: return "This information can't be used with this device."
            case .invalidEncoding: return "This information is in an invalid format."
            case .invalidSignature: return "The integrity of the information cannot be verified."
            case .missingRequiredProperties: return "The integrity of the information can't be verified due to required properties missing."
            }
        }

        public var recoverySuggestion: String? { self == .revokedCertificate ? "Try again." : nil }

    }

    public var payloadValue: SignedType {
        get throws {
            switch self {
            case .verified(let value): return value
            case .unverified(_, let error): throw error
            }
        }
    }

    public var unsafePayloadValue: SignedType {
        switch self {
        case .verified(let value), .unverified(let value, _): return value
        }
    }
}

extension VerificationResult: Equatable where SignedType: Equatable {}
extension VerificationResult: Hashable where SignedType: Hashable {}
extension VerificationResult: Sendable where SignedType: Sendable {}
extension VerificationResult: CustomDebugStringConvertible where SignedType: CustomDebugStringConvertible {
    public var debugDescription: String {
        switch self {
        case .verified(let value): return "verified(\(value.debugDescription))"
        case .unverified(let value, let error): return "unverified(\(value.debugDescription), \(error))"
        }
    }
}

public enum AppStore {
    public struct Environment: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let production = Self(rawValue: "Production")
        public static let sandbox = Self(rawValue: "Sandbox")
        public static let xcode = Self(rawValue: "Xcode")
    }

    public static var canMakePayments: Bool { false }
    public static func sync() async throws { throw StoreKitError.unsupported }
}

// Records are constructed only by an owned backend. There is no event source
// or signed transaction backend in this provider, so no records are emitted.
private struct TransactionRecord: Sendable {
    let backing: BackingValue
    let json: Data
    let id: UInt64
    let originalID: UInt64
    let productID: String
    let appBundleID: String
    let subscriptionGroupID: String?
    let purchaseDate: Date
    let expirationDate: Date?
    let revocationDate: Date?
    let environment: AppStore.Environment
    let offer: Transaction.Offer?
    let finish: @Sendable () async -> Void
}

public struct Transaction: Identifiable, Hashable, CustomDebugStringConvertible, Sendable {
    public struct OfferType: RawRepresentable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let introductory = Self(rawValue: 1)
        public static let promotional = Self(rawValue: 2)
        public static let code = Self(rawValue: 3)
    }

    public struct Offer: Hashable, Sendable {
        public let id: String?
        public let type: OfferType
        private init(id: String?, type: OfferType) { self.id = id; self.type = type }
    }

    public enum RefundRequestError: Error, Hashable, Sendable { case duplicateRequest, failed }
    public enum RefundRequestStatus: Hashable, Sendable { case success, userCancelled }

    private let record: TransactionRecord
    private init(record: TransactionRecord) { self.record = record }

    public var id: UInt64 { record.id }
    public var originalID: UInt64 { record.originalID }
    public var productID: String { record.productID }
    public var appBundleID: String { record.appBundleID }
    public var subscriptionGroupID: String? { record.subscriptionGroupID }
    public var purchaseDate: Date { record.purchaseDate }
    public var expirationDate: Date? { record.expirationDate }
    public var revocationDate: Date? { record.revocationDate }
    public var environment: AppStore.Environment { record.environment }
    public var offer: Offer? { record.offer }
    public var offerType: OfferType? { record.offer?.type }
    public var jsonRepresentation: Data { record.json }
    public var debugDescription: String { String(describing: record.backing) }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.record.backing == rhs.record.backing }
    public func hash(into hasher: inout Hasher) { hasher.combine(record.backing) }
    public func finish() async { await record.finish() }

    public struct Transactions: AsyncSequence {
        public typealias Element = VerificationResult<Transaction>
        public struct AsyncIterator: AsyncIteratorProtocol {
            public mutating func next() async -> Element? { nil }
        }
        fileprivate init() {}
        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator() }
    }

    public static var all: Transactions { Transactions() }
    public static var currentEntitlements: Transactions { Transactions() }
    public static var unfinished: Transactions { Transactions() }
    public static var updates: Transactions { Transactions() }
}

public struct Storefront: Identifiable, Sendable {
    public let countryCode: String
    public let id: String
    private init(countryCode: String, id: String) { self.countryCode = countryCode; self.id = id }
    public static var current: Storefront? { get async { nil } }
}

private struct AppTransactionRecord: Sendable {
    let backing: BackingValue
    let json: Data
    let environment: AppStore.Environment
}

public struct AppTransaction: Hashable, CustomDebugStringConvertible, Sendable {
    private let record: AppTransactionRecord
    private init(record: AppTransactionRecord) { self.record = record }
    public var environment: AppStore.Environment { record.environment }
    public var jsonRepresentation: Data { record.json }
    public var debugDescription: String { String(describing: record.backing) }
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.record.backing == rhs.record.backing }
    public func hash(into hasher: inout Hasher) { hasher.combine(record.backing) }
    public static var shared: VerificationResult<AppTransaction> { get async throws { throw StoreKitError.unsupported } }
}
