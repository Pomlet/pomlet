import Foundation

@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedString {
    public enum AttributeRunBoundaries: Hashable, Sendable {
        case paragraph
        case character(Character)
    }
    public struct AttributeInvalidationCondition: Hashable, Sendable {
        private let attributeName: String?
        private init(attributeName: String?) { self.attributeName = attributeName }
        public static let textChanged = Self(attributeName: nil)
        public static func attributeChanged<Key: AttributedStringKey>(_ key: Key.Type) -> Self {
            Self(attributeName: Key.name)
        }
        public static func attributeChanged<Key: AttributedStringKey>(_ key: KeyPath<AttributeDynamicLookup, Key>) -> Self {
            Self(attributeName: Key.name)
        }
    }
}

@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedString: @unchecked Sendable {}
@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedSubstring: @unchecked Sendable {}

@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedString {
    public struct UTF8View: BidirectionalCollection, Sendable {
        public typealias Element = UTF8.CodeUnit
        public typealias Index = AttributedString.Index
        public typealias SubSequence = Self
        private let string: String
        private let bounds: Range<String.Index>

        fileprivate init(string: String, bounds: Range<String.Index>) {
            self.string = string
            self.bounds = bounds
        }
        public var startIndex: Index { Index(characterIndex: bounds.lowerBound) }
        public var endIndex: Index { Index(characterIndex: bounds.upperBound) }
        public var count: Int { string.utf8.distance(from: bounds.lowerBound, to: bounds.upperBound) }
        public func index(after i: Index) -> Index {
            precondition(i >= startIndex && i < endIndex)
            return Index(characterIndex: string.utf8.index(after: i.characterIndex))
        }
        public func index(before i: Index) -> Index {
            precondition(i > startIndex && i <= endIndex)
            return Index(characterIndex: string.utf8.index(before: i.characterIndex))
        }
        public func index(_ i: Index, offsetBy distance: Int) -> Index {
            let result = Index(characterIndex: string.utf8.index(i.characterIndex, offsetBy: distance))
            precondition(result >= startIndex && result <= endIndex)
            return result
        }
        public func index(_ i: Index, offsetBy distance: Int, limitedBy limit: Index) -> Index? {
            guard let result = string.utf8.index(i.characterIndex, offsetBy: distance, limitedBy: limit.characterIndex) else { return nil }
            let index = Index(characterIndex: result)
            return index >= startIndex && index <= endIndex ? index : nil
        }
        public func distance(from start: Index, to end: Index) -> Int {
            string.utf8.distance(from: start.characterIndex, to: end.characterIndex)
        }
        public subscript(index: Index) -> Element {
            precondition(index >= startIndex && index < endIndex)
            return string.utf8[index.characterIndex]
        }
        public subscript(range: Range<Index>) -> Self {
            precondition(range.lowerBound >= startIndex && range.upperBound <= endIndex)
            return Self(string: string, bounds: range.lowerBound.characterIndex..<range.upperBound.characterIndex)
        }
    }
}
@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedStringProtocol {
    public var utf8: AttributedString.UTF8View {
        AttributedString.UTF8View(string: __guts.string, bounds: startIndex.characterIndex..<endIndex.characterIndex)
    }
}

@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedString {
    public struct UTF16View: BidirectionalCollection, Sendable {
        public typealias Element = UTF16.CodeUnit
        public typealias Index = AttributedString.Index
        public typealias SubSequence = Self
        private let string: String
        private let bounds: Range<String.Index>

        fileprivate init(string: String, bounds: Range<String.Index>) {
            self.string = string
            self.bounds = bounds
        }
        public var startIndex: Index { Index(characterIndex: bounds.lowerBound) }
        public var endIndex: Index { Index(characterIndex: bounds.upperBound) }
        public var count: Int { string.utf16.distance(from: bounds.lowerBound, to: bounds.upperBound) }
        public func index(after i: Index) -> Index {
            precondition(i >= startIndex && i < endIndex)
            return Index(characterIndex: string.utf16.index(after: i.characterIndex))
        }
        public func index(before i: Index) -> Index {
            precondition(i > startIndex && i <= endIndex)
            return Index(characterIndex: string.utf16.index(before: i.characterIndex))
        }
        public func index(_ i: Index, offsetBy distance: Int) -> Index {
            let result = Index(characterIndex: string.utf16.index(i.characterIndex, offsetBy: distance))
            precondition(result >= startIndex && result <= endIndex)
            return result
        }
        public func index(_ i: Index, offsetBy distance: Int, limitedBy limit: Index) -> Index? {
            guard let result = string.utf16.index(i.characterIndex, offsetBy: distance, limitedBy: limit.characterIndex) else { return nil }
            let index = Index(characterIndex: result)
            return index >= startIndex && index <= endIndex ? index : nil
        }
        public func distance(from start: Index, to end: Index) -> Int {
            string.utf16.distance(from: start.characterIndex, to: end.characterIndex)
        }
        public subscript(index: Index) -> Element {
            precondition(index >= startIndex && index < endIndex)
            return string.utf16[index.characterIndex]
        }
        public subscript(range: Range<Index>) -> Self {
            precondition(range.lowerBound >= startIndex && range.upperBound <= endIndex)
            return Self(string: string, bounds: range.lowerBound.characterIndex..<range.upperBound.characterIndex)
        }
    }
}
@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension AttributedStringProtocol {
    public var utf16: AttributedString.UTF16View {
        AttributedString.UTF16View(string: __guts.string, bounds: startIndex.characterIndex..<endIndex.characterIndex)
    }
}
