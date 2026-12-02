import Foundation

private enum WitnessTag: AttributedStringKey {
    typealias Value = String
    static let name = "org.pomlet.protocol-witness.tag"
    static let inheritedByAddedText = false
}

private struct WitnessScope: AttributeScope {
    let tag: WitnessTag
}

extension AttributeScopes {
    fileprivate var witness: WitnessScope.Type { WitnessScope.self }
}

extension AttributeDynamicLookup {
    fileprivate subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<WitnessScope, T>) -> T { self[T.self] }
}

@inline(never) private func keyProperties<K: AttributedStringKey>(_: K.Type) {
    precondition(K.name == WitnessTag.name)
    precondition(!K.inheritedByAddedText)
    precondition(K.runBoundaries == nil && K.invalidationConditions == nil)
}

@inline(never) private func exercise<S: AttributedStringProtocol>(_ value: inout S, raw: String) {
    precondition(value.startIndex != value.endIndex)
    precondition(Array(value.characters) == Array(raw))
    precondition(Array(value.unicodeScalars) == Array(raw.unicodeScalars))
    precondition(value.runs.count == 1)
    precondition(String(value[value.startIndex..<value.endIndex].characters) == raw)
    value[WitnessTag.self] = "direct"
    precondition(value[WitnessTag.self] == "direct")
    value.tag = "dynamic"
    precondition(value.tag == "dynamic")
    value.witness.tag = "scoped"
    precondition(value.witness.tag == "scoped")
    let copy = value
    precondition(copy == value && copy.hashValue == value.hashValue)
    precondition(!value.description.isEmpty)
    var attributes = AttributeContainer()
    attributes[WitnessTag.self] = "merged"
    value.mergeAttributes(attributes, mergePolicy: .keepNew)
    precondition(value[WitnessTag.self] == "merged" && copy[WitnessTag.self] == "scoped")
    value.setAttributes(AttributeContainer())
    precondition(value[WitnessTag.self] == nil)
}

@main private struct Main {
    static func main() {
        keyProperties(WitnessTag.self)
        let raw = "Aé👨‍👩‍👧‍👦Z"
        var value = AttributedString(raw)
        exercise(&value, raw: raw)
        var slice = value[value.startIndex..<value.endIndex]
        exercise(&slice, raw: raw)
        FileHandle.standardError.write(Data("PASS SDK custom key/scope and generic attributed protocol witnesses\n".utf8))
    }
}
