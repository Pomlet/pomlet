// Written from the public macOS 26 SDK interface (WidgetKit.swiftmodule). Darling runs no widget host, so every
// query reports that the app has no widgets and reloads do nothing.
import Foundation

public enum WidgetFamily: Int, CustomDebugStringConvertible, CustomStringConvertible, Sendable, Hashable {
    case systemSmall
    case systemMedium
    case systemLarge
    case systemExtraLarge
    case systemExtraLargePortrait
    case accessoryCorner
    case accessoryCircular
    case accessoryRectangular
    case accessoryInline

    public var description: String {
        switch self {
        case .systemSmall: "systemSmall"
        case .systemMedium: "systemMedium"
        case .systemLarge: "systemLarge"
        case .systemExtraLarge: "systemExtraLarge"
        case .systemExtraLargePortrait: "systemExtraLargePortrait"
        case .accessoryCorner: "accessoryCorner"
        case .accessoryCircular: "accessoryCircular"
        case .accessoryRectangular: "accessoryRectangular"
        case .accessoryInline: "accessoryInline"
        }
    }

    public var debugDescription: String { "WidgetFamily.\(description)" }
}

public struct WidgetInfo: Sendable, Identifiable, Hashable {
    public let family: WidgetFamily
    public let kind: String

    public var id: WidgetInfo { self }
}

public class WidgetCenter {
    public static let shared = WidgetCenter()

    public struct UserInfoKey {
        public static let kind = "kind"
        public static let family = "family"
        public static let activityID = "activityID"
    }

    init() {}

    public func invalidateConfigurationRecommendations() {}

    @preconcurrency public func getCurrentConfigurations(
        _ completion: @escaping @Sendable (Result<[WidgetInfo], any Error>) -> Void
    ) {
        DispatchQueue.global().async { completion(.success([])) }
    }

    public func currentConfigurations() async throws -> [WidgetInfo] { [] }

    public func reloadTimelines(ofKind kind: String) {}

    public func reloadAllTimelines() {}
}
