// Compile-only interface for the installed macOS 10.15 Apple Swift overlay.
// Never link this file or deploy a library compiled from it.
// Locale fields verified from installed libswiftFoundation reflection and VWT:
// _wrapped:NSLocale, _autoupdating:Bool; size 9, stride 16; nonfrozen.
@_exported import Foundation // Underlying Objective-C Clang module.

public protocol ReferenceConvertible: CustomStringConvertible, CustomDebugStringConvertible, Hashable {
    associatedtype ReferenceType: NSObject, NSCopying
}

public struct Locale: Hashable, Equatable, ReferenceConvertible {
    public typealias ReferenceType = NSLocale
    public typealias LanguageDirection = NSLocale.LanguageDirection

    private var _wrapped: NSLocale
    private var _autoupdating: Bool

    public init(identifier: String) { fatalError("Compile-only declaration") }
    public var identifier: String { fatalError("Compile-only declaration") }
    public var regionCode: String? { fatalError("Compile-only declaration") }
    public var description: String { fatalError("Compile-only declaration") }
    public var debugDescription: String { fatalError("Compile-only declaration") }
    public static var current: Self { fatalError("Compile-only declaration") }
    public static var preferredLanguages: [String] { fatalError("Compile-only declaration") }
    public static func == (lhs: Self, rhs: Self) -> Bool { fatalError("Compile-only declaration") }
    public func hash(into hasher: inout Hasher) { fatalError("Compile-only declaration") }
}
