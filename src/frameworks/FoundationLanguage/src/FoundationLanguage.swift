import Foundation

@available(macOS 13.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 13.0)
extension Locale {
    public struct LanguageCode: Hashable, Codable, Sendable, ExpressibleByStringLiteral {
        public var identifier: String

        public init(_ identifier: String) { self.identifier = identifier }
        public init(stringLiteral value: String) { self.init(value) }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.identifier.lowercased() == rhs.identifier.lowercased()
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(identifier.lowercased())
        }
    }

    public struct Region: Hashable, Codable, Sendable, ExpressibleByStringLiteral {
        public var identifier: String

        public init(_ identifier: String) { self.identifier = identifier }
        public init(stringLiteral value: String) { self.init(value) }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.identifier.lowercased() == rhs.identifier.lowercased()
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(identifier.lowercased())
        }
    }

    public struct Language: Hashable, Codable, Sendable {
        private let identifier: String

        public init(identifier: String) {
            var buffer = [CChar](repeating: 0, count: 512)
            let length = identifier.withCString {
                oriel_locale_components_identifier($0, &buffer, Int32(buffer.count))
            }
            self.identifier = length >= 0 && length < buffer.count ? String(cString: buffer) : identifier
        }

        public var languageCode: Locale.LanguageCode? {
            var buffer = [CChar](repeating: 0, count: 128)
            let length = identifier.withCString {
                oriel_locale_language_code($0, &buffer, Int32(buffer.count))
            }
            guard length > 0 && length < buffer.count else { return nil }
            return Locale.LanguageCode(String(cString: buffer))
        }

        public var maximalIdentifier: String {
            guard !identifier.isEmpty else { return "" }

            var buffer = [CChar](repeating: 0, count: 128)
            var length = identifier.withCString {
                oriel_locale_maximal_identifier($0, &buffer, Int32(buffer.count))
            }
            guard length >= 0 else { return String(identifier.map { $0 == "_" ? "-" : $0 }) }

            if length >= buffer.count {
                buffer = [CChar](repeating: 0, count: Int(length) + 1)
                length = identifier.withCString {
                    oriel_locale_maximal_identifier($0, &buffer, Int32(buffer.count))
                }
                guard length >= 0 && length < buffer.count else { return String(identifier.map { $0 == "_" ? "-" : $0 }) }
            }

            return String(String(cString: buffer).map { $0 == "_" ? "-" : $0 })
        }

        public var characterDirection: NSLocale.LanguageDirection {
            let direction = maximalIdentifier.withCString { oriel_locale_character_direction($0) }
            return NSLocale.LanguageDirection(rawValue: UInt(direction))!
        }
    }

    public var language: Locale.Language {
        Locale.Language(identifier: identifier)
    }

    public var region: Locale.Region? {
        regionCode.map { Locale.Region($0) }
    }
}
