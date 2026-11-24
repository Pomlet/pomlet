// Written from the public macOS 26 SDK interface (Accessibility.swiftmodule). Darling has no assistive
// technology clients, so notifications are accepted and dropped.
import Foundation

extension AttributeScopes {
    public var accessibility: AccessibilityAttributes.Type { AccessibilityAttributes.self }

    public struct AccessibilityAttributes: AttributeScope {
        public let accessibilityHeadingLevel: HeadingLevelAttribute
    }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(
        dynamicMember keyPath: KeyPath<AttributeScopes.AccessibilityAttributes, T>
    ) -> T {
        self[T.self]
    }
}

extension AttributeScopes.AccessibilityAttributes {
    @frozen public enum HeadingLevelAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey,
        ObjectiveCConvertibleAttributedStringKey, Sendable
    {
        public typealias Value = HeadingLevel
        public typealias ObjectiveCValue = NSNumber

        public static var name: String { "AXHeadingLevel" }
        public static let markdownName = "headingLevel"

        public static func decodeMarkdown(from decoder: any Decoder) throws -> HeadingLevel {
            let level = try decoder.singleValueContainer().decode(Int.self)
            guard let value = HeadingLevel(rawValue: level) else {
                throw CocoaError(.coderInvalidValue)
            }
            return value
        }

        public static func objectiveCValue(for value: HeadingLevel) throws -> NSNumber {
            NSNumber(value: value.rawValue)
        }

        public static func value(for object: NSNumber) throws -> HeadingLevel {
            guard let value = HeadingLevel(rawValue: Int(truncating: object)) else {
                throw CocoaError(.coderInvalidValue)
            }
            return value
        }

        public enum HeadingLevel: Int, Codable, Sendable, Hashable {
            case unspecified, h1, h2, h3, h4, h5, h6
        }
    }
}

public protocol _AccessibilityNotifications {
    associatedtype _Info
    func post()
}

extension _AccessibilityNotifications {
    public func post() {}
}

public enum AccessibilityNotification {
    public struct Announcement: _AccessibilityNotifications {
        public typealias _Info = NSAttributedString

        let announcement: NSAttributedString

        public init(_ announcement: AttributedString) {
            self.announcement = NSAttributedString(string: String(announcement.characters))
        }

        public init(_ announcement: String) {
            self.announcement = NSAttributedString(string: announcement)
        }

        public init(_ announcement: NSAttributedString) {
            self.announcement = announcement
        }
    }

    public struct LayoutChanged: _AccessibilityNotifications {
        public typealias _Info = Any?

        public init(_ element: Any? = nil) {}
    }

    public struct ScreenChanged: _AccessibilityNotifications {
        public typealias _Info = Any?

        public init(_ element: Any? = nil) {}
    }

    public struct PageScrolled: _AccessibilityNotifications {
        public typealias _Info = NSAttributedString

        let announcement: NSAttributedString

        public init(_ announcement: AttributedString) {
            self.announcement = NSAttributedString(string: String(announcement.characters))
        }

        public init(_ announcement: String) {
            self.announcement = NSAttributedString(string: announcement)
        }

        public init(_ announcement: NSAttributedString) {
            self.announcement = announcement
        }
    }
}
