// Compile-only interface for the installed Apple Swift Foundation overlay.
// Emit its module only; never link or deploy implementations from this file.
// Notification's nonfrozen fields follow vendored Darwin Notification.swift.
@_exported import Foundation // Underlying Objective-C Clang module.

public protocol ReferenceConvertible: CustomStringConvertible, CustomDebugStringConvertible, Hashable {
    associatedtype ReferenceType: NSObject, NSCopying
}

public struct Notification: ReferenceConvertible, Equatable, Hashable {
    public typealias ReferenceType = NSNotification
    public typealias Name = NSNotification.Name
    public var name: Name
    public var object: Any?
    public var userInfo: [AnyHashable: Any]?

    public init(name: Name, object: Any? = nil, userInfo: [AnyHashable: Any]? = nil) {
        fatalError("Compile-only declaration")
    }
    public func hash(into hasher: inout Hasher) { fatalError("Compile-only declaration") }
    public static func == (lhs: Self, rhs: Self) -> Bool { fatalError("Compile-only declaration") }
    public var description: String { fatalError("Compile-only declaration") }
    public var debugDescription: String { fatalError("Compile-only declaration") }
}

extension Notification: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSNotification { fatalError("Compile-only declaration") }
    public static func _forceBridgeFromObjectiveC(_ source: NSNotification, result: inout Self?) {
        fatalError("Compile-only declaration")
    }
    public static func _conditionallyBridgeFromObjectiveC(_ source: NSNotification, result: inout Self?) -> Bool {
        fatalError("Compile-only declaration")
    }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSNotification?) -> Self {
        fatalError("Compile-only declaration")
    }
}

// Clang's NSString-backed extensible enums require the overlay's String bridge.
// These signatures link to the installed Foundation implementation.
extension String: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSString { fatalError("Compile-only declaration") }
    public static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout String?) {
        fatalError("Compile-only declaration")
    }
    public static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout String?) -> Bool {
        fatalError("Compile-only declaration")
    }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> String {
        fatalError("Compile-only declaration")
    }
}
