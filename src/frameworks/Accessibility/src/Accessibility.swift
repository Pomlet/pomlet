// From the public macOS 26 SDK interface (Accessibility.swiftmodule). Darling has no assistive
// technology clients, so notifications are accepted and dropped.
import Foundation

extension AttributeScopes {
    public var accessibility: AccessibilityAttributes.Type { AccessibilityAttributes.self }

    public struct AccessibilityAttributes: AttributeScope {
        public let accessibilityHeadingLevel: HeadingLevelAttribute
        @available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
        public let accessibilitySpeechAnnouncementPriority: AnnouncementPriorityAttribute
        public let accessibilitySpeechIncludesPunctuation: IncludesPunctuationAttribute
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

    // Whether all punctuation (true) or none (false) is spoken; without it the user's setting applies. The SDK does
    // not publish the key's name or Markdown name, so they are chosen here like AXHeadingLevel's.
    @frozen public enum IncludesPunctuationAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey,
        Sendable
    {
        public typealias Value = Bool

        public static var name: String { "AXSpeechIncludesPunctuation" }
        public static let markdownName = "speechIncludesPunctuation"
    }

    // The SDK does not publish this key's name or the priorities' raw values. Like AXHeadingLevel, the name is
    // chosen here, so archived attributed strings carry the priority only between Darling processes.
    @available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
    @frozen public enum AnnouncementPriorityAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey,
        ObjectiveCConvertibleAttributedStringKey, Sendable
    {
        public typealias Value = AnnouncementPriority
        public typealias ObjectiveCValue = NSString

        public static var name: String { "AXAnnouncementPriority" }
        public static let markdownName = "announcementPriority"

        public static func objectiveCValue(for value: AnnouncementPriority) throws -> NSString {
            value.rawValue as NSString
        }

        public static func value(for object: NSString) throws -> AnnouncementPriority {
            guard let value = AnnouncementPriority(rawValue: object as String) else {
                throw CocoaError(.coderInvalidValue)
            }
            return value
        }

        public enum AnnouncementPriority: String, Codable, Sendable {
            case low
            case `default`
            case high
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
