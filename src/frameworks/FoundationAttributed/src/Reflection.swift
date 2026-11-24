#if canImport(ReflectionC)
internal import ReflectionC
#endif

@discardableResult
internal func _orielForEachFieldType(of type: Any.Type, body: (Any.Type) -> Bool) -> Bool {
    guard !(type is AnyClass) else { return false }
    let metadata = unsafeBitCast(type, to: UnsafeRawPointer.self)
    let count = oriel_reflection_field_count(metadata)
    for index in 0..<count {
        guard let child = oriel_reflection_field_type(metadata, index) else { continue }
        let fieldType = unsafeBitCast(child, to: Any.Type.self)
        if !body(fieldType) { return false }
    }
    return true
}

/// Reports direct struct storage without traversing referenced or nested values.
@_spi(OrielCompatibility)
@discardableResult
public func orielForEachStoredField<Value>(of type: Value.Type, body: (Any.Type, Int) -> Bool) -> Bool {
    let metadata = unsafeBitCast(type, to: UnsafeRawPointer.self)
    guard oriel_reflection_is_struct(metadata) else { return false }
    let count = oriel_reflection_field_count(metadata)
    guard count >= 0 && count <= 1024 else { return false }

    for index in 0..<count {
        guard let child = oriel_reflection_field_type(metadata, index) else { return false }
        let offset = oriel_reflection_field_offset(metadata, index)
        guard offset >= 0 && offset <= MemoryLayout<Value>.size else { return false }
        if !body(unsafeBitCast(child, to: Any.Type.self), offset) { return false }
    }
    return true
}
