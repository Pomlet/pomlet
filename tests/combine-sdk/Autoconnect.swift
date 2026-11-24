import Combine
import Darwin

var log: [String] = []
final class Token: Cancellable {
  func cancel() { log.append("disconnect") }
  deinit { log.append("token deinit") }
}
final class Sub: Subscription {
  var cancelled = false
  func request(_ demand: Subscribers.Demand) { if !cancelled { log.append("request") } }
  func cancel() {
    if !cancelled {
      cancelled = true
      log.append("upstream cancel")
    }
  }
  deinit { log.append("sub deinit") }
}
final class Source: ConnectablePublisher {
  typealias Output = Int
  typealias Failure = Never
  var complete = false
  func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
    log.append("receive")
    let subscription = Sub()
    subscriber.receive(subscription: subscription)
    if !subscription.cancelled {
      precondition(subscriber.receive(42) == .max(7))
    }
    if complete { subscriber.receive(completion: .finished) }
  }
  func connect() -> any Cancellable {
    log.append("connect")
    return Token()
  }
}
final class Sink: Subscriber {
  typealias Input = Int
  typealias Failure = Never
  var subscription: (any Subscription)?
  var values: [Int] = []
  var earlyCancel = false
  func receive(subscription: any Subscription) {
    log.append("subscription")
    self.subscription = subscription
    if earlyCancel { subscription.cancel() } else { subscription.request(.unlimited) }
  }
  func receive(_ value: Int) -> Subscribers.Demand {
    values.append(value)
    return .max(7)
  }
  func receive(completion: Subscribers.Completion<Never>) { log.append("completion") }
}
@main struct Main {
  static func main() {
    for scenario in ["normal", "early", "complete"] {
      log = []
      let source = Source()
      source.complete = scenario == "complete"
      let auto = source.autoconnect()
      let a = Sink()
      a.earlyCancel = scenario == "early"
      auto.receive(subscriber: a)
      precondition(a.values == (scenario == "early" ? [] : [42]))
      precondition(log.filter { $0 == "connect" }.count == 1)
      precondition(log.first == "receive")
      precondition(log.last == "connect")
      let b = Sink()
      auto.receive(subscriber: b)
      precondition(log.filter { $0 == "connect" }.count == 1)
      a.subscription?.cancel()
      precondition(!log.contains("disconnect"))
      // Native Autoconnect decrements its connection count on repeated cancellation,
      // even when the upstream subscription makes cancellation idempotent.
      a.subscription?.cancel()
      precondition(log.filter { $0 == "disconnect" }.count == 1)
      b.subscription?.cancel()
      let c = Sink()
      auto.receive(subscriber: c)
      precondition(log.filter { $0 == "connect" }.count == 2)
      c.subscription?.cancel()
      precondition(log.filter { $0 == "disconnect" }.count == 2)
    }
    log = []
    let source = Source()
    var automatic: Publishers.Autoconnect<Source>? = source.autoconnect()
    weak var retained = automatic
    let receiver = Sink()
    automatic!.receive(subscriber: receiver)
    automatic = nil
    precondition(retained != nil)
    receiver.subscription = nil
    precondition(retained == nil)
    precondition(log.contains("token deinit"))
    precondition(!log.contains("disconnect"))
    print("Autoconnect lifecycle PASS")
  }
}
