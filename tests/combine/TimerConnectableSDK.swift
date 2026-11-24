import Foundation
import Combine

func verify<P: ConnectablePublisher>(_ publisher: P) where P.Output == Date, P.Failure == Never {
    let automatic = publisher.autoconnect()
    let typed: Publishers.Autoconnect<P> = automatic
    withExtendedLifetime(typed.upstream) {}
    precondition(MemoryLayout<P>.size > 0)
}
@main struct TimerProbe {
    static func main() {
        verify(Timer.publish(every: 60, on: .main, in: .default))
        print("Foundation TimerPublisher ConnectablePublisher PASS")
    }
}
