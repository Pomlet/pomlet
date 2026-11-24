import Combine
import Darwin
let name=CommandLine.arguments[1]
let value:Subscribers.Demand
switch name {
case "subtract-demand": value = .max(1) - .max(2)
case "subtract-int": value = .max(1) - 2
case "subtract-min": value = .max(1) - Int.min
case "add-negative": value = .max(1) + -2
case "multiply-negative": value = .max(1) * -2
case "multiply-overflow": value = .max(Int.max) * 2
case "multiply-zero": value = .unlimited * 0
case "subtract-negative": value = .max(1) - -2
case "unlimited-negative": value = .unlimited * -2
case "add-overflow": value = .max(Int.max) + 1
case "max-negative": value = .max(-1)
default: fatalError(name)
}
print(name,value)
