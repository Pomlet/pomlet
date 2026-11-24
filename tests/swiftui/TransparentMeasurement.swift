@testable import SwiftUI
import AppKit
import Combine

private final class MeasurementSubscription: Subscription {
    private var active = true

    func request(_ demand: Subscribers.Demand) {}

    func cancel() {
        guard active else { return }
        active = false
        MeasurementPublisher.cancelCount += 1
    }
}

private struct MeasurementPublisher: Publisher {
    typealias Output = Int
    typealias Failure = Never
    static var subscriptionCount = 0
    static var cancelCount = 0

    func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
        Self.subscriptionCount += 1
        subscriber.receive(subscription: MeasurementSubscription())
    }
}

// Native macOS 26.3.1 SDK oracle returns 28x15 for these wrappers at
// zero, finite and infinite proposals, and at the fixedSize ideal.
@main private struct TransparentMeasurementOwned {
    @MainActor static func main() {
        _ = NSApplication.shared
        let leaf = Rectangle().frame(width: 28, height: 15)
        let entries: [(String, AnyView)] = [
            ("appearance", AnyView(leaf.onAppear {}.onDisappear {})),
            ("change", AnyView(leaf.onChange(of: 1) { _ in })),
            ("change2", AnyView(leaf.onChange(of: 1, initial: true) { _, _ in })),
            ("clip", AnyView(leaf.clipShape(Rectangle()))),
            ("scrollReader", AnyView(ScrollViewReader { _ in leaf })),
            ("longPress", AnyView(leaf.onLongPressGesture {})),
            ("contentShape", AnyView(leaf.contentShape(Rectangle()))),
            ("shadow", AnyView(leaf.shadow(radius: 2))),
            ("tap", AnyView(leaf.onTapGesture {})),
            ("help", AnyView(leaf.help("fixture"))),
            ("subscription", AnyView(leaf.onReceive(MeasurementPublisher()) { _ in })),
            ("identity", AnyView(leaf.id(17))),
            ("alignment", AnyView(leaf.alignmentGuide(.top) { $0[.top] })),
            ("hidden", AnyView(leaf.hidden())),
            ("background", AnyView(leaf.background(Rectangle().frame(width: 80, height: 60)))),
            ("overlay", AnyView(leaf.overlay(Rectangle().frame(width: 80, height: 60)))),
            ("foreground", AnyView(leaf.foregroundStyle(Color.red, Color.blue).foregroundStyle(Color.red))),
            ("nested", AnyView(leaf.onAppear {}.contentShape(Rectangle()).shadow(radius: 2)
                .onTapGesture {}.help("fixture").onReceive(MeasurementPublisher()) { _ in }.id(17)))
        ]
        let proposals = [ProposedViewSize(width: nil, height: nil),
            ProposedViewSize(width: 0, height: 0), ProposedViewSize(width: 80, height: 60),
            ProposedViewSize(width: .infinity, height: .infinity)]
        for (name, view) in entries {
            guard let native = nativeControllerContent(view, bounds: .zero) else { fatalError("native wrapper") }
            let mount = HostedControllerMount(native)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 80, height: 60),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = mount.controller.view
            precondition(mount.controller.view.window === window)
            for proposal in proposals {
                let measured = mount.measure(proposal)
                print("TRANSPARENT OWNED", name, measured as Any)
                fflush(nil)
                precondition(measured == CGSize(width: 28, height: 15))
            }
            mount.dismantle()
            withExtendedLifetime(window) {}
        }
        precondition(MeasurementPublisher.subscriptionCount > 0)
        precondition(MeasurementPublisher.cancelCount == MeasurementPublisher.subscriptionCount)
        print("TRANSPARENT OWNED MOUNTED PROPOSAL IDEAL NESTED SUBSCRIPTION CLEANUP PASS")
    }
}
