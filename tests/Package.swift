// swift-tools-version: 6.0
import PackageDescription

struct Fixture {
    let directory: String
    let source: String
    var name: String { String(source.dropLast(".swift".count)) }
}

let ownedSources = [
    "AccessibilityActions.swift", "AccessibilityAdjustableAction.swift", "AccessibilityFocused.swift",
    "AccessibilityRespondsToUserInteraction.swift", "AccessibilityScrollAction.swift", "AccessibilityTextModifiers.swift",
    "AnyView.swift",
    "AspectRatioLayout.swift", "BackgroundShape.swift", "BackgroundStyle.swift",
    "Binding.swift", "BodyMetadata.swift", "Button.swift",
    "ButtonLocalized.swift", "ButtonMeasurement.swift", "Callbacks.swift",
    "Clip.swift", "Color.swift", "ColorValues.swift",
    "ContentShape.swift", "ControllerInitialization.swift", "Divider.swift",
    "DynamicBodyMeasurement.swift", "FlexFrameMeasurement.swift", "Font.swift",
    "ForEach.swift", "ForegroundStyle2.swift", "FormControls.swift", "FrameLayout.swift",
    "GeometryReader.swift", "GestureWrappers.swift", "GridMeasurement.swift",
    "GridNested.swift", "Hidden.swift", "HierarchicalStyle.swift",
    "HostRootUpdate.swift", "HostingCompressionResistance.swift", "HoverRegion.swift", "Image.swift", "Layers.swift",
    "LazyState.swift", "LazyVGrid.swift", "LeadingAlignment.swift", "LegacyAccessibilityHidden.swift",
    "LinearGradient.swift", "Mask.swift", "MaskReuse.swift",
    "MatchedGeometryLifecycle.swift", "MeasurementTraversal.swift", "NSViewRepresentable.swift",
    "NSColorFromColor.swift", "NamedAccessibilityActions.swift", "NamespaceInstallation.swift", "NativeController.swift",
    "NativeEnvironment.swift", "ObservedObject.swift", "OnChangeTwoValue.swift",
    "PaddingGeometry.swift", "Popover.swift", "ProgressView.swift", "ResolvedColor.swift",
    "Scale.swift", "ScrollInitialTop.swift", "ScrollMeasurement.swift",
    "ScrollResize.swift", "ScrollView.swift", "ScrollViewReader.swift",
    "Section.swift", "Shadow.swift", "Shape.swift",
    "ShapeIdleMaskRevision.swift", "StateObject.swift", "SymbolRenderingMode.swift",
    "SystemImage.swift", "SystemSymbolProvider.swift", "SystemSymbolVectors.swift",
    "TapHelp.swift", "Text.swift", "TextMeasurement.swift", "Toggle.swift",
    "Timeline.swift", "TrackingRendering.swift", "TransparentMeasurement.swift",
    "VStackHeight.swift", "VerticalStack.swift", "VisualEffectMeasurement.swift",
]

let sharedSources = [
    "AccessibilityFocusState.swift", "AccessibilityHidden.swift", "AccessibilityText.swift",
    "AccessibilityTraits.swift", "AlignmentGuide.swift", "AlignmentKeys.swift",
    "BaselineAlignments.swift", "BodyStyleMetadata.swift", "ButtonStyle.swift",
    "ButtonTitle.swift", "CapsuleStrokes.swift", "ContentSizeCategory.swift",
    "CustomBody.swift", "DynamicTypeRange.swift", "EnabledEnvironment.swift",
    "EnvironmentFont.swift", "FlexFrameLayout.swift", "ForegroundColor.swift",
    "GestureAdapters.swift", "GestureCore.swift", "GestureState.swift",
    "HStack.swift", "LocalizedText.swift", "MatchedGeometry.swift",
    "MatchedGeometryAnimation.swift", "OffsetEffect.swift", "OnChangeZero.swift",
    "OpenURLAction.swift", "Padding.swift", "ProposedViewSize.swift",
    "RoundedRectangle.swift", "SafeAreaIgnoring.swift", "ScaleDamage.swift", "SizeClass.swift",
    "SubscriptionView.swift", "TextAlignmentEnvironment.swift", "TextLineStyle.swift",
    "TextTracking.swift", "UnevenRoundedRectangle.swift", "WithAnimation.swift", "ZIndex.swift",
]

let fixtures = ownedSources.map { Fixture(directory: "swiftui", source: $0) }
    + sharedSources.map { Fixture(directory: "swiftui-shared", source: $0) }
var fixtureNames: Set<String> = []
for fixture in fixtures {
    precondition(fixtureNames.insert(fixture.name).inserted, "Duplicate owned fixture: " + fixture.name)
}
let privateFixtures: Set<String> = [
    "AccessibilityAdjustableAction",
    "AccessibilityFocusState",
    "AccessibilityFocused",
    "AccessibilityRespondsToUserInteraction",
    "AccessibilityScrollAction",
    "BackgroundShape",
    "BackgroundStyle",
    "ButtonMeasurement",
    "ContentShape",
    "DynamicBodyMeasurement",
    "FlexFrameMeasurement",
    "ForegroundStyle2",
    "GeometryReader",
    "GridMeasurement",
    "HierarchicalStyle",
    "LeadingAlignment",
    "LegacyAccessibilityHidden",
    "LinearGradient",
    "Mask",
    "MaskReuse",
    "MatchedGeometryLifecycle",
    "MeasurementTraversal",
    "NamedAccessibilityActions",
    "NamespaceInstallation",
    "NativeEnvironment",
    "PaddingGeometry",
    "ProgressView",
    "ScrollMeasurement",
    "Shadow",
    "ShapeIdleMaskRevision",
    "SymbolRenderingMode",
    "SystemSymbolProvider",
    "SystemSymbolVectors",
    "TapHelp",
    "TextMeasurement",
    "Timeline",
    "TransparentMeasurement",
    "VStackHeight",
    "VisualEffectMeasurement",
]
let package = Package(
    name: "PomletOwnedSwiftUIControls",
    platforms: [.macOS(.v14)],
    products: fixtures.map {
        .executable(name: $0.name + "-test", targets: ["Owned" + $0.name])
    },
    dependencies: [.package(path: "../src/frameworks/AppIntents")],
    targets: fixtures.map { fixture in
        var settings: [SwiftSetting] = []
        if privateFixtures.contains(fixture.name) {
            settings.append(.unsafeFlags(["-Xfrontend", "-disable-access-control"]))
        }
        if fixture.name == "GridMeasurement" { settings.append(.define("OWNED")) }
        if fixture.name == "MaskReuse" { settings.append(.define("MASK_PASS_CANDIDATE")) }
        return .executableTarget(
            name: "Owned" + fixture.name,
            dependencies: [.product(name: "PomletSwiftUIRuntime", package: "appintents")],
            path: fixture.directory,
            exclude: fixtures.filter { $0.directory == fixture.directory && $0.source != fixture.source }.map(\.source),
            sources: [fixture.source],
            swiftSettings: settings,
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@loader_path"])]
        )
    },
    swiftLanguageModes: [.v5]
)
