import Foundation
import OrielUTTypeBackend
@_exported import UniformTypeIdentifiers

public struct UTType: @unchecked Sendable {
    private let reference: UTTypeReference

    private init(reference: UTTypeReference) {
        self.reference = reference
    }

    public init?(_ identifier: String) {
        guard let object = OrielUTTypeCreateRegistered(identifier) as? UTTypeReference else {
            return nil
        }
        self.reference = object
    }

    public init?(filenameExtension: String, conformingTo supertype: UTType = .data) {
        guard let object = OrielUTTypeCreateForExtension(filenameExtension, supertype.reference) as? UTTypeReference else {
            return nil
        }
        self.reference = object
    }

    public var identifier: String {
        OrielUTTypeIdentifier(reference)
    }

    public func conforms(to type: UTType) -> Bool {
        OrielUTTypeConforms(reference, type.reference)
    }

    private static func constant(_ identifier: String) -> UTType {
        UTType(reference: OrielUTTypeCreateConstant(identifier) as! UTTypeReference)
    }

    public static var item: UTType { constant("public.item") }
    public static var content: UTType { constant("public.content") }
    public static var data: UTType { constant("public.data") }
    public static var text: UTType { constant("public.text") }
    public static var plainText: UTType { constant("public.plain-text") }
    public static var image: UTType { constant("public.image") }
    public static var pdf: UTType { constant("com.adobe.pdf") }
    public static var png: UTType { constant("public.png") }
    public static var jpeg: UTType { constant("public.jpeg") }
    public static var rtf: UTType { constant("public.rtf") }
    public static var json: UTType { constant("public.json") }
    public static var commaSeparatedText: UTType { constant("public.comma-separated-values-text") }
    public static var heic: UTType { constant("public.heic") }
    public static var heif: UTType { constant("public.heif") }
}

extension UTType: Equatable, Hashable {
    public static func == (lhs: UTType, rhs: UTType) -> Bool {
        lhs.identifier.caseInsensitiveCompare(rhs.identifier) == .orderedSame
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(identifier.lowercased())
    }
}

extension UTType: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { identifier }
    public var debugDescription: String { identifier }
}

extension UTType: ReferenceConvertible {
    public typealias ReferenceType = UTTypeReference
    public typealias _ObjectiveCType = UTTypeReference

    public func _bridgeToObjectiveC() -> UTTypeReference {
        reference
    }

    public static func _forceBridgeFromObjectiveC(_ source: UTTypeReference, result: inout UTType?) {
        result = UTType(reference: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: UTTypeReference, result: inout UTType?) -> Bool {
        result = UTType(reference: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: UTTypeReference?) -> UTType {
        precondition(source != nil, "Cannot bridge a nil UTType reference")
        return UTType(reference: source!)
    }
}
