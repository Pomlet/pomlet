// SwiftUI compatibility runtime: onCommand.
import AppKit
import ObjectiveC

public extension View {
    nonisolated func onCommand(_ selector: Selector, perform action: (() -> Void)?) -> some View {
        modifier(NativeCommandModifier(selector: selector, action: action))
    }
}

private struct NativeCommandModifier: ViewModifier, HostedViewModifier {
    let selector: Selector
    let action: (() -> Void)?
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeCommandContent(content: content, selector: selector, action: action)
    }
}

private struct NativeCommandContent<Content: View>: NativeTransparentContent {
    let content: Content
    let selector: Selector
    let action: (() -> Void)?
    func makeNSViewController(context: Context) -> NativeCommandController { NativeCommandController() }
    func updateNSViewController(_ controller: NativeCommandController, context: Context) {
        controller.update(content, selector: selector, action: action)
    }
    static func dismantleNSViewController(_ controller: NativeCommandController, coordinator: Void) { controller.dismantle() }
}

// Actions sent up the responder chain reach the view around the content, which performs the command while
// it has an action and does not respond to the selector without one, so the chain continues past it.
@MainActor private final class NativeCommandView: LayerContainer {
    private static var installed: Set<Selector> = []
    var commands: [Selector: () -> Void] = [:]

    static func install(_ selector: Selector) {
        guard !installed.contains(selector) else { return }
        installed.insert(selector)
        let perform: @convention(block) (NativeCommandView, AnyObject?) -> Void = { view, _ in
            MainActor.assumeIsolated { view.commands[selector]?() }
        }
        class_addMethod(NativeCommandView.self, selector, imp_implementationWithBlock(perform), "v@:@")
    }

    override func responds(to selector: Selector!) -> Bool {
        if let selector, Self.installed.contains(selector) { return commands[selector] != nil }
        return super.responds(to: selector)
    }
}

@MainActor private final class NativeCommandController: NativeWrappingController {
    override func makeContainer() -> LayerContainer { NativeCommandView(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }

    func update<Content: View>(_ content: Content, selector: Selector, action: (() -> Void)?) {
        NativeCommandView.install(selector)
        (view as! NativeCommandView).commands = action.map { [selector: $0] } ?? [:]
        update(content)
    }
}
