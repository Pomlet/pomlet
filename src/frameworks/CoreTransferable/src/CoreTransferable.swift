// Written from the public macOS 26 SDK interface (CoreTransferable.swiftmodule). It declares the protocols and
// the URL conformance apps name; Darling has no drag, share or paste service that would ask for a representation.
import Foundation

public protocol TransferRepresentation<Item>: Sendable {
    associatedtype Item: Transferable
    associatedtype Body: TransferRepresentation
    var body: Body { get }
}

@preconcurrency public protocol Transferable: Sendable {
    associatedtype Representation: TransferRepresentation
    static var transferRepresentation: Representation { get }
}

extension Never {
    public typealias Body = Never

    public var body: Never {
        switch self {}
    }
}

extension Never: TransferRepresentation {
    public typealias Item = Never
}

extension Never: Transferable {
    public typealias Representation = Never

    public static var transferRepresentation: Never {
        fatalError("Never has no transfer representation")
    }
}

// The file URL itself is the transferred item.
struct _URLRepresentation: TransferRepresentation {
    typealias Item = URL

    var body: Never {
        fatalError("_URLRepresentation is a primitive representation")
    }
}

extension URL: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        _URLRepresentation()
    }
}
