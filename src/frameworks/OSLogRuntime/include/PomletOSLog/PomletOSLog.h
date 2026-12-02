#pragma once

#include <os/log.h>

// Preserve the backend's C ABI and owned Objective-C result while exposing its
// factory as a free Swift function rather than the SDK overlay initializer.
os_log_t _Nonnull PomletOSLogCreate(const char * _Nonnull subsystem, const char * _Nonnull category)
    __asm__("_os_log_create")
    __attribute__((ns_returns_retained))
    __attribute__((nonnull))
    __attribute__((swift_name("pomletCreateLog(subsystem:category:)")));
