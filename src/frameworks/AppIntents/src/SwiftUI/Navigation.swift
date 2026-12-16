// SwiftUI compatibility runtime: NavigationStack and NavigationPath.
// Pomlet has no navigation destinations yet, so a stack shows its root view whatever its path holds.
import AppKit

public struct NavigationPath: Equatable {
    private var elements: [AnyHashable]

    public init() { elements = [] }

    public init<S: Sequence>(_ elements: S) where S.Element: Hashable {
        self.elements = elements.map { AnyHashable($0) }
    }

    public var count: Int { elements.count }
    public var isEmpty: Bool { elements.isEmpty }

    public mutating func append<V: Hashable>(_ value: V) {
        elements.append(AnyHashable(value))
    }

    public mutating func removeLast(_ k: Int = 1) {
        elements.removeLast(k)
    }
}

public struct NavigationStack<Data, Root: View>: View {
    fileprivate let root: Root

    public init(root: () -> Root) where Data == NavigationPath {
        self.root = root()
    }

    public init(path: Binding<NavigationPath>, root: () -> Root) where Data == NavigationPath {
        self.root = root()
    }

    public init(path: Binding<Data>, root: () -> Root)
        where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.root = root()
    }

    public var body: some View { root }
}

extension NavigationStack: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [root] }
}

public struct TabBarPlacement: Hashable, Sendable {
    private let id: UInt8

    public static var sidebar: Self { Self(id: 0) }
    public static var bottomBar: Self { Self(id: 1) }
}
