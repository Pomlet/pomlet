import Darwin

func requirements(_ handle: UnsafeMutableRawPointer, _ name: String) -> (UInt32, UInt32, [UInt32]) {
    guard let descriptor = dlsym(handle, "$s7Combine" + name + "Mp") else { fatalError("Missing descriptor \(name)") }
    let words = descriptor.assumingMemoryBound(to: UInt32.self)
    let signature = words[3]
    let count = words[4]
    let firstRequirement = descriptor.advanced(by: 24 + Int(signature) * 12)
    let flags = (0..<Int(count)).map {
        firstRequirement.advanced(by: $0 * 8).load(as: UInt32.self) & 0x1f
    }
    return (words[0], signature, flags)
}

let sdk = dlopen("/System/Library/Frameworks/Combine.framework/Combine", RTLD_LAZY | RTLD_LOCAL)!
let own = dlopen(CommandLine.arguments[1], RTLD_LAZY | RTLD_LOCAL)!
for name in ["20ConnectablePublisher", "9Publisher", "10Subscriber", "12Subscription", "11Cancellable", "06CustomA21IdentifierConvertible"] {
    let native = requirements(sdk, name)
    let candidate = requirements(own, name)
    precondition(native.0 == candidate.0 && native.1 == candidate.1 && native.2 == candidate.2, "Protocol ABI mismatch \(name): \(native) vs \(candidate)")
    print(name, candidate)
}
print("COMBINE PROTOCOL ABI PASS")
