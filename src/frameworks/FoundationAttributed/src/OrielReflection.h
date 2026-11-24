#ifndef ORIEL_REFLECTION_H
#define ORIEL_REFLECTION_H
#include <stdint.h>
#include <stdbool.h>

intptr_t oriel_reflection_field_count(const void *type);
const void *oriel_reflection_field_type(const void *type, intptr_t index);
bool oriel_reflection_is_struct(const void *type);
intptr_t oriel_reflection_field_offset(const void *type, intptr_t index);
#endif
