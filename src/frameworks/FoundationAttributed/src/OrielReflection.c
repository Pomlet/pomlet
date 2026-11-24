// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Runtime ABI declarations follow Swift swift-6.2-RELEASE:
// https://github.com/swiftlang/swift/blob/swift-6.2-RELEASE/stdlib/public/runtime/ReflectionMirror.cpp
// https://github.com/swiftlang/swift/blob/swift-6.2-RELEASE/stdlib/public/SwiftShims/swift/shims/Reflection.h
// Upstream declarations: Copyright (c) 2014-2020 Apple Inc. and Swift project authors.

#include "OrielReflection.h"
#include <stdbool.h>
#include <stddef.h>

// Swift 6.2 stdlib/public/SwiftShims/swift/shims/Reflection.h.
// The runtime entry points use swiftcall; these wrappers expose the C ABI.
typedef struct {
    const char *name;
    void (*freeFunc)(const char *);
    bool isStrong;
    bool isVar;
} OrielFieldReflectionMetadata;

_Static_assert(sizeof(OrielFieldReflectionMetadata) == 24, "64-bit reflection field size");
_Static_assert(offsetof(OrielFieldReflectionMetadata, isStrong) == 16, "reflection ownership offset");
_Static_assert(offsetof(OrielFieldReflectionMetadata, isVar) == 17, "reflection mutability offset");

extern intptr_t __attribute__((swiftcall)) swift_reflectionMirror_recursiveCount(const void *type);
extern const void *__attribute__((swiftcall)) swift_reflectionMirror_recursiveChildMetadata(const void *type, intptr_t index, OrielFieldReflectionMetadata *field);

intptr_t oriel_reflection_field_count(const void *type) {
    return swift_reflectionMirror_recursiveCount(type);
}

const void *oriel_reflection_field_type(const void *type, intptr_t index) {
    OrielFieldReflectionMetadata field = {0};
    const void *result = swift_reflectionMirror_recursiveChildMetadata(type, index, &field);
    if (field.freeFunc)
        field.freeFunc(field.name);
    return result;
}

extern intptr_t __attribute__((swiftcall)) swift_reflectionMirror_recursiveChildOffset(const void *type, intptr_t index);
extern uintptr_t __attribute__((swiftcall)) swift_getMetadataKind(const void *type);

bool oriel_reflection_is_struct(const void *type) {
    // Swift ABI MetadataKind::Struct (MetadataKindIsNonHeap | 0).
    return swift_getMetadataKind(type) == 0x200;
}

intptr_t oriel_reflection_field_offset(const void *type, intptr_t index) {
    return swift_reflectionMirror_recursiveChildOffset(type, index);
}
