# Bounded stored-field reflection

The OrielCompatibility SPI `orielForEachStoredField(of:body:)` enumerates direct struct field types and byte offsets through Swift's existing reflection runtime. It rejects classes, enums, optionals and tuples, limits traversal to1024 fields, checks returned offsets against the value's actual MemoryLayout and stops when its caller returns false. Nested struct fields are returned as fields; referenced or nested values are not traversed or retained.

The implementation extends the existing C-ABI bridge with Swift's swiftcall recursiveChildOffset and metadata-kind entry points. Declarations are verified against Swift6.2's ReflectionMirror.cpp; struct classification uses the published SwiftABI Struct metadata kind. It does not modify metadata or inspect an instance's unrelated data.

The compiled SPI-client fixture compares each returned type and offset against actual MemoryLayout key paths in a mixed struct containing a nested struct and reference. It verifies early stop, unsupported-type rejection and owner release. The existing FoundationAttributed Unicode/runs/COW/scope/UTF regression also passes unchanged.
