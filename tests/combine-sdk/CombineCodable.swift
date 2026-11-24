import Foundation
import Combine
import Darwin

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message)
}

enum Failure: String, Error, Codable { case oops }

@main struct Main {
    static func main() throws {
        fputs("COMBINE CODABLE ENTER\n", stderr)
        for demand: Subscribers.Demand in [.none,.max(4),.unlimited] {
            let data = try JSONEncoder().encode(demand)
            let decoded = try JSONDecoder().decode(Subscribers.Demand.self, from: data)
            check(decoded == demand, "demand Codable roundtrip")
        }
        for completion: Subscribers.Completion<Failure> in [.finished,.failure(.oops)] {
            let data = try JSONEncoder().encode(completion)
            let decoded = try JSONDecoder().decode(Subscribers.Completion<Failure>.self, from: data)
            check(decoded == completion, "completion Codable roundtrip")
        }
        fputs("COMBINE CODABLE PASS\n", stderr)
    }
}
