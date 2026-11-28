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
    let subscription: Product.SubscriptionInfo?
    let priceLocale: Locale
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
    public var subscription: SubscriptionInfo? { record.subscription }
    public var priceFormatStyle: Decimal.FormatStyle.Currency {
        Decimal.FormatStyle.Currency(code: record.priceLocale.currency?.identifier ?? "USD", locale: record.priceLocale)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.record.backing == rhs.record.backing }
    public func hash(into hasher: inout Hasher) { hasher.combine(record.backing) }

    public struct PurchaseOption: Hashable, Sendable {
        private let key: String
        private let value: BackingValue
        private init(key: String, value: BackingValue) { self.key = key; self.value = value }

        public static func appAccountToken(_ token: UUID) -> Self {
            Self(key: "appAccountToken", value: .string(token.uuidString))
        }

        public static func custom(key: String, value: String) -> Self { Self(key: key, value: .string(value)) }
        public static func custom(key: String, value: Double) -> Self { Self(key: key, value: .number(value)) }
        public static func custom(key: String, value: Bool) -> Self { Self(key: key, value: .bool(value)) }

        public static func promotionalOffer(offerID: String, keyID: String, nonce: UUID, signature: Data, timestamp: Int) -> Self {
            Self(key: "promotionalOffer", value: .dictionary([
                "offerID": .string(offerID), "keyID": .string(keyID), "nonce": .string(nonce.uuidString),
                "signature": .string(signature.base64EncodedString()), "timestamp": .bigInt(Int64(timestamp)),
            ]))
        }
    }

    public enum PurchaseResult: Sendable {
        case success(VerificationResult<Transaction>)
        case userCancelled
        case pending
    }

    // There is no App Store purchase service either; a purchase fails like products(for:).
    @MainActor public func purchase(options: Set<PurchaseOption> = []) async throws -> PurchaseResult {
        throw StoreKitError.unsupported
    }

    public struct SubscriptionPeriod: Hashable, Sendable {
        public enum Unit: Hashable, Sendable {
            case day
            case week
            case month
            case year
        }

        public let unit: Unit
        public let value: Int
    }

    public struct SubscriptionOffer: Hashable, Sendable {
        public struct OfferType: RawRepresentable, Hashable, Sendable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let introductory = Self(rawValue: "introductory")
            public static let promotional = Self(rawValue: "promotional")
            public static let winBack = Self(rawValue: "winBack")
        }

        public struct PaymentMode: RawRepresentable, Hashable, Sendable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let payAsYouGo = Self(rawValue: "payAsYouGo")
            public static let payUpFront = Self(rawValue: "payUpFront")
            public static let freeTrial = Self(rawValue: "freeTrial")
        }

        public let id: String?
        public let type: OfferType
        public let price: Decimal
        public let displayPrice: String
        public let period: SubscriptionPeriod
        public let periodCount: Int
        public let paymentMode: PaymentMode
    }

    public struct SubscriptionInfo: Hashable, Sendable {
        public struct RenewalState: RawRepresentable, Hashable, Sendable {
            public let rawValue: Int
            public init(rawValue: Int) { self.rawValue = rawValue }
            public static let subscribed = Self(rawValue: 1)
            public static let expired = Self(rawValue: 2)
            public static let inBillingRetryPeriod = Self(rawValue: 3)
            public static let inGracePeriod = Self(rawValue: 4)
            public static let revoked = Self(rawValue: 5)
        }

        // Signed renewal information comes from the App Store, so none is constructed here.
        public struct RenewalInfo: Hashable, Sendable {
            public let originalTransactionID: UInt64
            public let currentProductID: String
            public let willAutoRenew: Bool
            public let autoRenewPreference: String?
            public let renewalDate: Date?
            public let offer: Transaction.Offer?
            public var offerType: Transaction.OfferType? { offer?.type }
        }

        public struct Status: Hashable, Sendable {
            public let state: RenewalState
            public let transaction: VerificationResult<Transaction>
            public let renewalInfo: VerificationResult<RenewalInfo>
        }

        public let introductoryOffer: SubscriptionOffer?
        public let promotionalOffers: [SubscriptionOffer]
        public let winBackOffers: [SubscriptionOffer]
        public let subscriptionGroupID: String
        public let subscriptionPeriod: SubscriptionPeriod

        // GUESS: without an App Store account nothing is known about earlier purchases; the documentation does not
        // say what an unreachable service answers, and "not eligible" keeps apps from advertising a trial they
        // cannot sell.
        public static func isEligibleForIntroOffer(for groupID: String) async -> Bool { false }

        public static func status(for groupID: String) async throws -> [Status] {
            throw StoreKitError.unsupported
        }
    }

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
    let originalPurchaseDate: Date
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
    public var originalPurchaseDate: Date { record.originalPurchaseDate }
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

    public var subscriptionStatus: Product.SubscriptionInfo.Status? {
        get async {
            guard let subscriptionGroupID, let statuses = try? await Product.SubscriptionInfo.status(for: subscriptionGroupID) else {
                return nil
            }
            return statuses.first { $0.transaction.unsafePayloadValue.originalID == originalID }
        }
    }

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
