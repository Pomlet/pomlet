import SwiftUI
import AppKit

// Group boxes show their label and content, sliders and steppers write their bindings, formatter text fields
// parse on commit, AnyLayout lays out like the layout it wraps, Path builders match Core Graphics, and the link,
// linear progress, separator and window background styles, monospaced digits, hover, move commands, traits,
// tab items, presentation sizing and named colors all mount.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func mount<Content: View>(_ content: Content) -> NSView {
    let host = NSHostingController(rootView: content)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    host.view.layoutSubtreeIfNeeded()
    return host.view
}

@MainActor private func texts(_ view: NSView) -> [String] { views(NSTextField.self, in: view).map(\.stringValue) }

private struct Key: _ViewTraitKey {
    static var defaultValue: Int { 0 }
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        precondition(Set(texts(mount(GroupBox("Title") { Text("Inside") }))) == ["Title", "Inside"], "a group box shows label and content")
        precondition(texts(mount(GroupBox { Text("Only") })) == ["Only"])

        var level = 0.25
        let slider = views(NSSlider.self, in: mount(Slider(value: Binding(get: { level }, set: { level = $0 }), in: 0...2)))
        precondition(slider.count == 1 && slider[0].doubleValue == 0.25 && slider[0].maxValue == 2, "the slider shows its value")
        slider[0].doubleValue = 1.5
        _ = slider[0].sendAction(slider[0].action, to: slider[0].target)
        precondition(level == 1.5, "moving the slider writes the value")

        var count = 9
        let stepped = mount(Stepper("Count", value: Binding(get: { count }, set: { count = $0 }), in: 0...10, step: 2))
        let stepper = views(NSStepper.self, in: stepped)
        precondition(stepper.count == 1 && texts(stepped) == ["Count"], "a stepper shows its label")
        stepper[0].doubleValue = stepper[0].doubleValue + stepper[0].increment
        _ = stepper[0].sendAction(stepper[0].action, to: stepper[0].target)
        precondition(count == 10, "stepping up stops at the upper bound")
        stepper[0].doubleValue = stepper[0].doubleValue - stepper[0].increment
        _ = stepper[0].sendAction(stepper[0].action, to: stepper[0].target)
        precondition(count == 8, "stepping down subtracts the step")

        var amount = 12
        let formatter = NumberFormatter()
        let field = views(NSTextField.self, in: mount(TextField("Amount", value: Binding(get: { amount }, set: { amount = $0 }),
                                                                formatter: formatter))).filter(\.isEditable)
        precondition(field.count == 1 && field[0].stringValue == "12", "the formatter shows the value")
        field[0].stringValue = "30"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field[0])
        precondition(amount == 12, "typing alone keeps the value")
        NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: field[0])
        precondition(amount == 30, "ending editing parses the text")

        let stacked = mount(AnyLayout(HStackLayout(spacing: 0)) { TupleView((Text("A").frame(width: 50), Text("B").frame(width: 50))) })
        let positions = views(NSTextField.self, in: stacked).map { ($0.stringValue, $0.convert($0.bounds, to: stacked).minX) }
        let a = positions.first { $0.0 == "A" }!, b = positions.first { $0.0 == "B" }!
        precondition(b.1 - a.1 == 50, "AnyLayout lays out like its horizontal stack")

        let native = CGMutablePath()
        native.move(to: CGPoint(x: 0, y: 0))
        native.addArc(tangent1End: CGPoint(x: 10, y: 0), tangent2End: CGPoint(x: 10, y: 10), radius: 4)
        native.addLines(between: [CGPoint(x: 10, y: 20), CGPoint(x: 0, y: 20)])
        native.addRect(CGRect(x: 1, y: 2, width: 3, height: 4))
        native.addArc(center: .zero, radius: 5, startAngle: 0, endAngle: .pi, clockwise: true)
        let built = Path { path in
            path.move(to: CGPoint(x: 0, y: 0))
            path.addArc(tangent1End: CGPoint(x: 10, y: 0), tangent2End: CGPoint(x: 10, y: 10), radius: 4)
            path.addLines([CGPoint(x: 10, y: 20), CGPoint(x: 0, y: 20)])
            path.addRect(CGRect(x: 1, y: 2, width: 3, height: 4))
            path.addArc(center: .zero, radius: 5, startAngle: .zero, endAngle: .radians(.pi), clockwise: true)
        }
        precondition(built == Path(native), "path builders match Core Graphics")
        let rounded = Path(roundedRect: CGRect(x: 0, y: 0, width: 20, height: 10), cornerRadius: 50)
        precondition(rounded == Path(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 20, height: 10), cornerWidth: 5, cornerHeight: 5, transform: nil)),
                     "corner radii fit the rectangle")

        let digits = views(NSTextField.self, in: mount(Text("0123").monospacedDigit()))
        precondition(digits.count == 1 && digits[0].font == NSFont.monospacedDigitSystemFont(ofSize: digits[0].font!.pointSize, weight: 0),
                     "monospaced digits use the monospaced digit font")

        precondition(NSColor(Color("NoSuchColor", bundle: .main)).alphaComponent == 0, "a missing named color is clear")

        let link = mount(Button("Open") {}.buttonStyle(LinkButtonStyle()))
        precondition(views(NSButton.self, in: link).count == 1 && !views(NSButton.self, in: link)[0].isBordered, "a link button is borderless")
        let linear = mount(ProgressView(value: 0.5).progressViewStyle(LinearProgressViewStyle()))
        func all(_ view: NSView) -> [NSView] { view.subviews + view.subviews.flatMap(all) }
        precondition(all(linear).contains { String(describing: type(of: $0)).contains("ProgressIndicator") },
                     "a linear progress view shows a bar")
        _ = mount(Rectangle().fill(SeparatorShapeStyle()))
        _ = mount(Rectangle().fill(WindowBackgroundShapeStyle()))

        var phases: [HoverPhase] = []
        precondition(texts(mount(Text("hover").onContinuousHover { phases.append($0) })) == ["hover"] && phases.isEmpty)
        precondition(texts(mount(Text("move").onMoveCommand { _ in })) == ["move"])
        precondition(MoveCommandDirection.up != .down)
        precondition(texts(mount(Text("trait")._trait(Key.self, 1))) == ["trait"])
        precondition(texts(mount(Text("tab").tabItem { Text("Item") })) == ["tab"])
        precondition(texts(mount(Text("sized").presentationSizing(.automatic))) == ["sized"])
        print("PASS")
    }
}
