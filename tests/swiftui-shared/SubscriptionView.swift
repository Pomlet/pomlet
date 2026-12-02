import AppKit
import Combine
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
import Darwin

private final class ThreadTask {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }

    static func start(_ action: @escaping () -> Void) -> pthread_t {
        var thread: pthread_t?
        let context = Unmanaged.passRetained(ThreadTask(action)).toOpaque()
        precondition(pthread_create(&thread, nil, { context in
            Unmanaged<ThreadTask>.fromOpaque(context).takeRetainedValue().action()
            return nil
        }, context) == 0)
        return thread!
    }
}

final class Source {
    var subscriptions = 0
    var cancellations = 0
    var delivery: ((Int) -> Void)?
    var completion: (() -> Void)?
}
final class Token: Subscription {
    let source: Source
    var cancelled = false
    init(_ source: Source) { self.source = source }
    func request(_ demand: Subscribers.Demand) { precondition(demand == .unlimited) }
    func cancel() {
        if cancelled { return }
        cancelled = true
        source.cancellations += 1
        source.delivery = nil
        source.completion = nil
    }
}
struct Events: Publisher {
    typealias Output = Int
    typealias Failure = Never
    let source: Source
    func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
        source.subscriptions += 1
        source.delivery = { _ = subscriber.receive($0) }
        source.completion = { subscriber.receive(completion: .finished) }
        subscriber.receive(subscription: Token(source))
    }
}
struct EqualEvents: Publisher, Equatable {
    typealias Output = Int
    typealias Failure = Never
    let source: Source
    static func == (a: Self, b: Self) -> Bool { a.source === b.source }
    func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
        Events(source: source).receive(subscriber: subscriber)
    }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("SUBSCRIPTION VIEW ENTER\n",stderr)
        func flush(_ view: NSView) {
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        func field(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField { return field }
            return view.subviews.compactMap(field).first
        }
        let first = Source(), second = Source()
        var values: [Int] = []
        func content(_ source: Source, _ adjustment: Int, color: Bool = false) -> some View {
            let child = color ? AnyView(Color.red) : AnyView(Text(verbatim: "events"))
            return child.onReceive(EqualEvents(source: source)) { values.append($0 + adjustment) }
        }
        autoreleasepool {
            var host: NSHostingController? = NSHostingController(rootView: content(first, 0))
            flush(host!.view)
            let initialField = field(host!.view)
            #if !POMLET_NATIVE_SDK
            precondition(initialField != nil)
            #endif
            first.delivery?(1)
            host!.rootView = content(first, 10)
            flush(host!.view)
            first.delivery?(2)
            precondition(first.subscriptions == 1 && first.cancellations == 0 && values == [1,12])
            #if !POMLET_NATIVE_SDK
            precondition(field(host!.view) === initialField, "unchanged child identity")
            #endif
            host!.rootView = content(first, 10, color: true)
            flush(host!.view)
            precondition(first.subscriptions == 1 && first.cancellations == 0, "child type change preserves subscription")
            host!.rootView = content(second, 20)
            flush(host!.view)
            second.delivery?(3)
            precondition(first.cancellations == 1 && second.subscriptions == 1 && values == [1,12,23])
            host = nil
        }
        precondition(second.cancellations == 1, "teardown cancellation")
        fputs("SUBSCRIPTION EQUAL LIFECYCLE PASS\n",stderr)
        func plain(_ source: Source, _ adjustment: Int) -> some View {
            Text(verbatim: "plain").onReceive(Events(source: source)) {
                precondition(Thread.isMainThread)
                values.append($0 + adjustment)
            }
        }
        autoreleasepool {
            var host: NSHostingController? = NSHostingController(rootView: plain(first, 0))
            flush(host!.view)
            host!.rootView = plain(first, 10)
            flush(host!.view)
            first.delivery?(4)
            precondition(first.subscriptions == 2 && first.cancellations == 1 && values.last == 14)
            host!.rootView = plain(second, 30)
            flush(host!.view)
            precondition(first.cancellations == 2 && second.subscriptions == 2)
            let accepted = second.delivery!
            let completed = DispatchSemaphore(value: 0)
            let thread = ThreadTask.start { accepted(5); completed.signal() }
            precondition(completed.wait(timeout: .now() + 5) == .success, "background publisher did not return")
            pthread_join(thread, nil)
            precondition(values.last == 14, "background delivery deferred")
            host = nil
        }
        precondition(second.cancellations == 2)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(values.last == 35, "accepted queued action survives teardown")
        fputs("SUBSCRIPTION PLAIN QUEUED LIFECYCLE PASS\n",stderr)
        fputs("SUBSCRIPTION VIEW PASS\n",stderr)
        fflush(stderr)
    }
}
