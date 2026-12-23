// SwiftUI compatibility runtime: ProgressView.
import AppKit

@MainActor public protocol ProgressViewStyle {
    associatedtype Body: View
    typealias Configuration = ProgressViewStyleConfiguration
    func makeBody(configuration: Configuration) -> Body
}

public struct ProgressViewStyleConfiguration {
    public struct Label: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Progress labels render their stored content") }
    }

    public struct CurrentValueLabel: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Progress labels render their stored content") }
    }

    public let fractionCompleted: Double?
    public var label: Label?
    public var currentValueLabel: CurrentValueLabel?
    fileprivate let alwaysIndeterminate: Bool
}

extension ProgressViewStyleConfiguration.Label: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

extension ProgressViewStyleConfiguration.CurrentValueLabel: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

public struct ProgressView<Label: View, CurrentValueLabel: View>: View {
    private let fraction: Double?
    private let label: Label?
    private let currentValueLabel: CurrentValueLabel?
    private let alwaysIndeterminate: Bool

    private init(fraction: Double?, label: Label?, currentValueLabel: CurrentValueLabel?, alwaysIndeterminate: Bool) {
        self.fraction = fraction
        self.label = label
        self.currentValueLabel = currentValueLabel
        self.alwaysIndeterminate = alwaysIndeterminate
    }

    public var body: some View {
        NativeStyledProgressContent(configuration: ProgressViewStyleConfiguration(
            fractionCompleted: fraction,
            label: label.map { ProgressViewStyleConfiguration.Label(content: AnyView($0)) },
            currentValueLabel: currentValueLabel.map { ProgressViewStyleConfiguration.CurrentValueLabel(content: AnyView($0)) },
            alwaysIndeterminate: alwaysIndeterminate))
    }
}

private func progressFraction<V: BinaryFloatingPoint>(_ value: V?, total: V) -> Double? {
    guard let value else { return nil }
    let result = Double(value / total)
    guard !result.isNaN, result >= 0 else { return nil }
    return min(result, 1)
}

public extension ProgressView where CurrentValueLabel == EmptyView {
    nonisolated init() where Label == EmptyView {
        self.init(fraction: nil, label: nil, currentValueLabel: nil, alwaysIndeterminate: true)
    }

    nonisolated init(label: () -> Label) {
        self.init(fraction: nil, label: label(), currentValueLabel: nil, alwaysIndeterminate: true)
    }

    nonisolated init(_ titleKey: LocalizedStringKey) where Label == Text {
        self.init(label: { Text(titleKey) })
    }

    @_disfavoredOverload nonisolated init<S: StringProtocol>(_ title: S) where Label == Text {
        self.init(label: { Text(verbatim: String(title)) })
    }
}

public extension ProgressView {
    nonisolated init<V: BinaryFloatingPoint>(value: V?, total: V = 1) where Label == EmptyView, CurrentValueLabel == EmptyView {
        self.init(fraction: progressFraction(value, total: total), label: nil, currentValueLabel: nil, alwaysIndeterminate: false)
    }

    nonisolated init<V: BinaryFloatingPoint>(value: V?, total: V = 1, label: () -> Label) where CurrentValueLabel == EmptyView {
        self.init(fraction: progressFraction(value, total: total), label: label(), currentValueLabel: nil, alwaysIndeterminate: false)
    }

    nonisolated init<V: BinaryFloatingPoint>(value: V?, total: V = 1, label: () -> Label, currentValueLabel: () -> CurrentValueLabel) {
        self.init(fraction: progressFraction(value, total: total), label: label(), currentValueLabel: currentValueLabel(), alwaysIndeterminate: false)
    }

    nonisolated init<V: BinaryFloatingPoint>(_ titleKey: LocalizedStringKey, value: V?, total: V = 1) where Label == Text, CurrentValueLabel == EmptyView {
        self.init(value: value, total: total, label: { Text(titleKey) })
    }

    @_disfavoredOverload nonisolated init<S: StringProtocol, V: BinaryFloatingPoint>(_ title: S, value: V?, total: V = 1) where Label == Text, CurrentValueLabel == EmptyView {
        self.init(value: value, total: total, label: { Text(verbatim: String(title)) })
    }

    nonisolated init(_ configuration: ProgressViewStyleConfiguration) where Label == ProgressViewStyleConfiguration.Label, CurrentValueLabel == ProgressViewStyleConfiguration.CurrentValueLabel {
        self.init(fraction: configuration.fractionCompleted, label: configuration.label, currentValueLabel: configuration.currentValueLabel, alwaysIndeterminate: configuration.alwaysIndeterminate)
    }
}

public struct CircularProgressViewStyle: ProgressViewStyle {
    private let tint: Color?

    nonisolated public init() { tint = nil }
    nonisolated public init(tint: Color) { self.tint = tint }

    @MainActor public func makeBody(configuration: Configuration) -> some View {
        NativeProgressContent(configuration: configuration, layout: .circular, tint: tint?.storage.renderColor ?? .controlAccentColor)
    }
}

public struct LinearProgressViewStyle: ProgressViewStyle {
    private let tint: Color?

    nonisolated public init() { tint = nil }
    nonisolated public init(tint: Color) { self.tint = tint }

    @MainActor public func makeBody(configuration: Configuration) -> some View {
        NativeProgressContent(configuration: configuration, layout: .bar, tint: tint?.storage.renderColor ?? .controlAccentColor)
    }
}

extension ProgressViewStyle where Self == LinearProgressViewStyle {
    @_alwaysEmitIntoClient public static var linear: LinearProgressViewStyle { .init() }
}

@MainActor private struct NativeProgressStyle {
    let makeBody: (ProgressViewStyleConfiguration) -> AnyView

    init<Style: ProgressViewStyle>(_ style: Style) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

@MainActor private var nativeProgressStyle: NativeProgressStyle?

private struct NativeProgressStyleContent<Content: View, Style: ProgressViewStyle>: NSViewControllerRepresentable {
    let content: Content
    let style: Style

    func makeNSViewController(context: Context) -> NativeSingleContentController { NativeSingleContentController() }
    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativeProgressStyle
        nativeProgressStyle = NativeProgressStyle(style)
        defer { nativeProgressStyle = previous }
        controller.update(content)
    }
    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) { controller.dismantle() }
}

public extension View {
    nonisolated func progressViewStyle<S: ProgressViewStyle>(_ style: S) -> some View {
        NativeProgressStyleContent(content: self, style: style)
    }
}

private struct NativeStyledProgressContent: NSViewControllerRepresentable {
    let configuration: ProgressViewStyleConfiguration

    func makeNSViewController(context: Context) -> NativeSingleContentController { NativeSingleContentController() }
    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let content = nativeProgressStyle?.makeBody(configuration)
            ?? AnyView(NativeProgressContent(configuration: configuration, layout: configuration.alwaysIndeterminate ? .circular : .bar, tint: .controlAccentColor))
        let previous = nativeProgressStyle
        nativeProgressStyle = nil
        defer { nativeProgressStyle = previous }
        controller.update(content)
    }
    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) { controller.dismantle() }
}

private enum NativeProgressLayout { case bar, circular }

private struct NativeProgressContent: NSViewControllerRepresentable {
    let configuration: ProgressViewStyleConfiguration
    let layout: NativeProgressLayout
    let tint: NSColor

    func makeNSViewController(context: Context) -> NativeProgressController { NativeProgressController() }
    func updateNSViewController(_ controller: NativeProgressController, context: Context) {
        controller.update(configuration: configuration, layout: layout, tint: tint)
    }
    static func dismantleNSViewController(_ controller: NativeProgressController, coordinator: Void) { controller.dismantle() }
}

@MainActor private final class NativeProgressController: NSViewController {
    private var labelMount: HostedControllerMount?
    private var valueMount: HostedControllerMount?
    private var labelType: ObjectIdentifier?
    private var valueType: ObjectIdentifier?
    private var labelSize = CGSize.zero
    private var valueSize = CGSize.zero
    private let indicator = NativeProgressIndicator(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
    private var stopIndicator: (() -> Void)?

    override func loadView() {
        let container = LayerContainer(frame: CGRect(x: 0, y: 0, width: 140, height: 20))
        view = container
        container.addSubview(indicator)
        container.resized = { [weak self] in self?.layoutChildren() }
        stopIndicator = { [indicator] in indicator.stopAnimation() }
    }

    deinit {
        let stop = stopIndicator
        let label = labelMount?.dismantle, value = valueMount?.dismantle
        if Thread.isMainThread { stop?(); label?(); value?() }
        else { DispatchQueue.main.async { stop?(); label?(); value?() } }
    }

    private func remove(_ mount: inout HostedControllerMount?, type: inout ObjectIdentifier?) {
        mount?.dismantle()
        mount?.controller.view.removeFromSuperview()
        mount?.controller.removeFromParent()
        mount = nil
        type = nil
    }

    private func updateMount<Value: View>(_ value: Value?, mount: inout HostedControllerMount?, type: inout ObjectIdentifier?) {
        guard let value, let native = nativeControllerContent(value, bounds: view.bounds) else { remove(&mount, type: &type); return }
        let newType = ObjectIdentifier(Swift.type(of: native))
        if type == newType { mount?.update(native); return }
        remove(&mount, type: &type)
        let created = HostedControllerMount(native)
        mount = created
        type = newType
        addChild(created.controller)
        view.addSubview(created.controller.view)
    }

    func update(configuration: ProgressViewStyleConfiguration, layout: NativeProgressLayout, tint: NSColor) {
        _ = view
        indicator.fraction = configuration.fractionCompleted
        indicator.layout = layout
        indicator.tint = tint
        updateMount(configuration.label, mount: &labelMount, type: &labelType)
        updateMount(configuration.currentValueLabel, mount: &valueMount, type: &valueType)
        labelSize = labelMount?.controller.view.frame.size ?? .zero
        valueSize = valueMount?.controller.view.frame.size ?? .zero
        indicator.updateAnimation()
        indicator.needsDisplay = true
        layoutChildren()
    }

    private func layoutChildren() {
        let labelHeight = labelMount == nil ? 0 : labelSize.height
        let valueHeight = valueMount == nil ? 0 : valueSize.height
        let labelsHeight = labelHeight + valueHeight
        let remainingHeight = max(0, view.bounds.height - labelsHeight)
        let height: CGFloat = indicator.layout == .circular ? min(20, remainingHeight) : min(6, remainingHeight)
        let width: CGFloat = indicator.layout == .circular ? height : view.bounds.width
        indicator.frame = CGRect(x: view.bounds.midX - width / 2, y: view.bounds.minY + labelsHeight + (remainingHeight - height) / 2, width: width, height: height)
        if let value = valueMount?.controller.view {
            value.frame = CGRect(x: view.bounds.midX - valueSize.width / 2, y: view.bounds.minY, width: valueSize.width, height: valueHeight)
        }
        if let label = labelMount?.controller.view {
            label.frame = CGRect(x: view.bounds.midX - labelSize.width / 2, y: view.bounds.minY + valueHeight, width: labelSize.width, height: labelHeight)
        }
    }

    func dismantle() {
        indicator.stopAnimation()
        remove(&labelMount, type: &labelType)
        remove(&valueMount, type: &valueType)
    }
}

@MainActor private final class NativeProgressTimerTarget: NSObject {
    weak var indicator: NativeProgressIndicator?
    @objc func fire(_ timer: Timer) { indicator?.advanceAnimation() }
}

@MainActor private final class NativeProgressIndicator: NSView {
    var fraction: Double?
    var layout = NativeProgressLayout.circular
    var tint = NSColor.controlAccentColor
    private(set) var phase = 0.0
    private var timer: Timer?
    private var timerTarget: NativeProgressTimerTarget?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateAnimation()
    }

    deinit { timer?.invalidate() }

    func updateAnimation() {
        guard fraction == nil, window != nil else { stopAnimation(); return }
        guard timer == nil else { return }
        let target = NativeProgressTimerTarget()
        target.indicator = self
        let created = Timer(timeInterval: 1.0 / 30, target: target, selector: #selector(NativeProgressTimerTarget.fire(_:)), userInfo: nil, repeats: true)
        timerTarget = target
        timer = created
        RunLoop.main.add(created, forMode: .default)
        RunLoop.main.add(created, forMode: .eventTracking)
        RunLoop.main.add(created, forMode: .modalPanel)
    }

    func stopAnimation() {
        timer?.invalidate()
        timer = nil
        timerTarget = nil
    }

    func advanceAnimation() {
        phase = (phase + 1.0 / 30).truncatingRemainder(dividingBy: 1)
        // The minimum one-point stroke extends beyond subpoint circles.
        let overflow: CGFloat = layout == .circular ? max(0, 1 - min(bounds.width, bounds.height)) : 0
        setNeedsDisplay(bounds.insetBy(dx: -overflow, dy: -overflow))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, bounds.width > 0, bounds.height > 0 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        if layout == .bar {
            let track = bounds
            tint.withAlphaComponent(0.15).setFill()
            NSBezierPath(rect: track).fill()
            context.clip(to: track)
            let rect: CGRect
            if let fraction { rect = CGRect(x: track.minX, y: track.minY, width: track.width * CGFloat(fraction), height: track.height) }
            else { rect = CGRect(x: track.minX + track.width * CGFloat(phase * 1.25 - 0.25), y: track.minY, width: track.width / 4, height: track.height) }
            tint.setFill()
            NSBezierPath(rect: rect).fill()
        } else {
            let diameter = min(bounds.width, bounds.height)
            let lineWidth: CGFloat = max(1, diameter / 10)
            let circle = CGRect(x: bounds.midX - diameter / 2 + lineWidth / 2, y: bounds.midY - diameter / 2 + lineWidth / 2, width: diameter - lineWidth, height: diameter - lineWidth)
            context.setLineWidth(lineWidth)
            context.setLineCap(.round)
            tint.withAlphaComponent(0.15).setStroke()
            context.strokeEllipse(in: circle)
            let start = Double.pi / 2 - (fraction == nil ? phase * 2 * Double.pi : 0)
            let end = start - 2 * Double.pi * (fraction ?? 0.25)
            if end < start {
                let arc = CGMutablePath()
                arc.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: (diameter - lineWidth) / 2, startAngle: CGFloat(start), endAngle: CGFloat(end), clockwise: true)
                tint.setStroke()
                context.addPath(arc)
                context.strokePath()
            }
        }
    }
}
