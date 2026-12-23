// SwiftUI compatibility runtime: group boxes, sliders and steppers.
import AppKit

public struct GroupBox<Label: View, Content: View>: View {
    fileprivate let label: Label
    fileprivate let content: Content

    public init(content: () -> Content, label: () -> Label) {
        self.label = label()
        self.content = content()
    }

    public init(label: Label, content: () -> Content) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TupleView((label, content
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .quaternaryLabelColor), in: RoundedRectangle(cornerRadius: 6))))
        }
    }
}

public extension GroupBox where Label == EmptyView {
    init(content: () -> Content) { self.init(label: EmptyView(), content: content) }
}

public extension GroupBox where Label == Text {
    init(_ titleKey: LocalizedStringKey, content: () -> Content) { self.init(label: Text(titleKey), content: content) }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, content: () -> Content) {
        self.init(label: Text(title), content: content)
    }
}

extension GroupBox: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

public struct Slider<Label: View, ValueLabel: View>: View {
    fileprivate let value: Binding<Double>
    fileprivate let bounds: ClosedRange<Double>
    fileprivate let label: Label
    fileprivate let onEditingChanged: (Bool) -> Void

    fileprivate init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, label: Label,
                                             onEditingChanged: @escaping (Bool) -> Void) {
        self.value = Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = V($0) })
        self.bounds = Double(bounds.lowerBound)...Double(bounds.upperBound)
        self.label = label
        self.onEditingChanged = onEditingChanged
    }

    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, label: () -> Label,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in })
        where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value: value, in: bounds, label: label(), onEditingChanged: onEditingChanged)
    }

    public var body: some View {
        HStack(spacing: 8) {
            TupleView((label, NativeSliderControl(value: value, bounds: bounds, onEditingChanged: onEditingChanged)))
        }
    }
}

public extension Slider where Label == EmptyView, ValueLabel == EmptyView {
    init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1,
                                 onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, label: EmptyView(), onEditingChanged: onEditingChanged)
    }
}

extension Slider: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

private struct NativeSliderControl: NSViewRepresentable {
    let value: Binding<Double>
    let bounds: ClosedRange<Double>
    let onEditingChanged: (Bool) -> Void

    func makeCoordinator() -> NativeSliderTarget { NativeSliderTarget() }

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider(frame: NSRect(x: 0, y: 0, width: 120, height: 21))
        slider.isContinuous = true
        slider.target = context.coordinator
        slider.action = #selector(NativeSliderTarget.changed(_:))
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.value = value
        context.coordinator.onEditingChanged = onEditingChanged
        if slider.minValue != bounds.lowerBound { slider.minValue = bounds.lowerBound }
        if slider.maxValue != bounds.upperBound { slider.maxValue = bounds.upperBound }
        if slider.doubleValue != value.wrappedValue { slider.doubleValue = value.wrappedValue }
        slider.applyEnabled(of: context.environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView slider: NSSlider, context: Context) -> CGSize? {
        CGSize(width: proposal.width.map { $0.isFinite ? $0 : 120 } ?? 120, height: 21)
    }
}

// Editing starts with the first change of a drag and ends when the mouse button is released.
@MainActor private final class NativeSliderTarget: NSObject {
    var value: Binding<Double>?
    var onEditingChanged: (Bool) -> Void = { _ in }
    private var isEditing = false

    @objc func changed(_ sender: NSSlider) {
        if !isEditing {
            isEditing = true
            onEditingChanged(true)
        }
        value?.wrappedValue = sender.doubleValue
        if NSApp.currentEvent?.type != .leftMouseDragged {
            isEditing = false
            onEditingChanged(false)
        }
    }
}

public struct Stepper<Label: View>: View {
    fileprivate let label: Label
    fileprivate let step: (Bool) -> Void
    fileprivate let onEditingChanged: (Bool) -> Void

    public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                               onEditingChanged: @escaping (Bool) -> Void = { _ in }, label: () -> Label) {
        self.label = label()
        self.onEditingChanged = onEditingChanged
        self.step = { up in
            let next = value.wrappedValue.advanced(by: up ? step : -step)
            value.wrappedValue = min(max(next, bounds.lowerBound), bounds.upperBound)
        }
    }

    public init<V: Strideable>(value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                               label: () -> Label) {
        self.label = label()
        self.onEditingChanged = onEditingChanged
        self.step = { up in value.wrappedValue = value.wrappedValue.advanced(by: up ? step : -step) }
    }

    public init(label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.label = label()
        self.onEditingChanged = onEditingChanged
        self.step = { up in (up ? onIncrement : onDecrement)?() }
    }

    public var body: some View {
        HStack(spacing: 4) {
            TupleView((label, NativeStepperControl(step: step, onEditingChanged: onEditingChanged)))
        }
    }
}

public extension Stepper where Label == Text {
    init<S: StringProtocol, V: Strideable>(_ title: S, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                                           onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.init(value: value, in: bounds, step: step, onEditingChanged: onEditingChanged) { Text(title) }
    }

    init<V: Strideable>(_ titleKey: LocalizedStringKey, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.init(value: value, in: bounds, step: step, onEditingChanged: onEditingChanged) { Text(titleKey) }
    }
}

extension Stepper: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

// The native stepper rests in the middle of its range, so each click shows its direction.
private struct NativeStepperControl: NSViewRepresentable {
    let step: (Bool) -> Void
    let onEditingChanged: (Bool) -> Void

    func makeCoordinator() -> NativeStepperTarget { NativeStepperTarget() }

    func makeNSView(context: Context) -> NSStepper {
        let stepper = NSStepper(frame: NSRect(x: 0, y: 0, width: 15, height: 22))
        stepper.minValue = 0
        stepper.maxValue = 2
        stepper.increment = 1
        stepper.valueWraps = false
        stepper.doubleValue = 1
        stepper.target = context.coordinator
        stepper.action = #selector(NativeStepperTarget.changed(_:))
        return stepper
    }

    func updateNSView(_ stepper: NSStepper, context: Context) {
        context.coordinator.step = step
        context.coordinator.onEditingChanged = onEditingChanged
        stepper.applyEnabled(of: context.environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView stepper: NSStepper, context: Context) -> CGSize? {
        CGSize(width: 15, height: 22)
    }
}

@MainActor private final class NativeStepperTarget: NSObject {
    var step: (Bool) -> Void = { _ in }
    var onEditingChanged: (Bool) -> Void = { _ in }

    @objc func changed(_ sender: NSStepper) {
        let up = sender.doubleValue > 1
        sender.doubleValue = 1
        onEditingChanged(true)
        step(up)
        onEditingChanged(false)
    }
}
