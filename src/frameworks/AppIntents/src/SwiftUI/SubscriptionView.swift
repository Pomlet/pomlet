// SwiftUI compatibility runtime: SubscriptionView.
import AppKit
import Combine

@frozen public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {
    public var content: Content
    public var publisher: PublisherType
    public var action: (PublisherType.Output) -> Void

    public init(content: Content, publisher: PublisherType, action: @escaping (PublisherType.Output) -> Void) {
        self.content = content
        self.publisher = publisher
        self.action = action
    }

    public typealias Body = Never
    public var body: Never { fatalError() }
}

public extension View {
    nonisolated func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping (P.Output) -> Void) -> some View where P.Failure == Never {
        SubscriptionView(content: self, publisher: publisher, action: action)
    }
}

private func nativeEquatablePublisherValuesEqual<Value: Equatable>(_ left: Value, _ right: Any) -> Bool {
    guard let right = right as? Value else { return false }
    return left == right
}

/// Native graphs reuse plain publisher wrappers whose stored references are unchanged.
/// Opaque values, custom mirrors, closures and non-Equatable enums conservatively resubscribe.
private func nativePublisherValuesEqual(_ left: Any, _ right: Any, depth: Int = 0) -> Bool {
    guard depth < 64, Swift.type(of: left) == Swift.type(of: right) else { return false }
    if let equatable = left as? any Equatable {
        return nativeEquatablePublisherValuesEqual(equatable, right)
    }
    guard !(left is any CustomReflectable) else { return false }
    let leftMirror = Mirror(reflecting: left)
    let rightMirror = Mirror(reflecting: right)
    if leftMirror.displayStyle == .class {
        return (left as AnyObject) === (right as AnyObject)
    }
    guard leftMirror.displayStyle == rightMirror.displayStyle else { return false }
    if leftMirror.displayStyle == .optional, leftMirror.children.isEmpty {
        return rightMirror.children.isEmpty
    }
    guard leftMirror.displayStyle == .struct || leftMirror.displayStyle == .tuple || leftMirror.displayStyle == .optional,
          !leftMirror.children.isEmpty, leftMirror.children.count == rightMirror.children.count else { return false }
    return zip(leftMirror.children, rightMirror.children).allSatisfy {
        $0.label == $1.label && nativePublisherValuesEqual($0.value, $1.value, depth: depth + 1)
    }
}

private final class NativeSubscriptionReceiver<Output>: Subscriber {
    typealias Input = Output
    typealias Failure = Never

    private let lock = NSLock()
    private var active = true
    private var subscription: (any Subscription)?
    private var action: ((Output) -> Void)?

    init(action: @escaping (Output) -> Void) {
        self.action = action
    }

    deinit { cancel() }

    func updateAction(_ newAction: @escaping (Output) -> Void) {
        lock.lock()
        guard active else { lock.unlock(); return }
        let previous = action
        action = newAction
        lock.unlock()
        withExtendedLifetime(previous) {}
    }

    func receive(subscription newSubscription: any Subscription) {
        lock.lock()
        let accept = active && subscription == nil
        if accept { subscription = newSubscription }
        lock.unlock()

        if accept { newSubscription.request(.unlimited) }
        else { newSubscription.cancel() }
    }

    func receive(_ input: Output) -> Subscribers.Demand {
        lock.lock()
        let acceptedAction = action
        lock.unlock()
        if let acceptedAction {
            if Thread.isMainThread { acceptedAction(input) }
            else { DispatchQueue.main.async { acceptedAction(input) } }
        }
        return .none
    }

    func receive(completion: Subscribers.Completion<Never>) {
        cancel()
    }

    func cancel() {
        lock.lock()
        let previousSubscription = subscription
        let previousAction = action
        subscription = nil
        action = nil
        active = false
        lock.unlock()

        previousSubscription?.cancel()
        withExtendedLifetime(previousAction) {}
    }
}

@MainActor private final class NativeSubscriptionController<P: Publisher>: NativeSingleContentController where P.Failure == Never {
    private var publisher: P?
    private var receiver: NativeSubscriptionReceiver<P.Output>?

    deinit { receiver?.cancel() }

    func update<Content: View>(_ content: Content, publisher newPublisher: P, action: @escaping (P.Output) -> Void) {
        super.update(content)
        if let publisher, nativePublisherValuesEqual(publisher, newPublisher) {
            receiver?.updateAction(action)
            return
        }
        receiver?.cancel()
        publisher = newPublisher
        let next = NativeSubscriptionReceiver(action: action)
        receiver = next
        newPublisher.receive(subscriber: next)
    }

    func stopListening() {
        receiver?.cancel()
        receiver = nil
        publisher = nil
    }
}

private struct NativeSubscriptionContent<P: Publisher, Content: View>: NativeTransparentContent where P.Failure == Never {
    let content: Content
    let publisher: P
    let action: (P.Output) -> Void

    func makeNSViewController(context: Context) -> NativeSubscriptionController<P> { NativeSubscriptionController<P>() }
    func updateNSViewController(_ controller: NativeSubscriptionController<P>, context: Context) {
        controller.update(content, publisher: publisher, action: action)
    }
    static func dismantleNSViewController(_ controller: NativeSubscriptionController<P>, coordinator: Void) {
        controller.stopListening()
        controller.dismantle()
    }
}

extension SubscriptionView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        [NativeSubscriptionContent(content: content, publisher: publisher, action: action)]
    }
}
