# Keyboard event factory metadata

The public NSEvent keyboard factory preserves the supplied timestamp, including zero, and numeric window number. It reuses the existing keyboard initializer and its character-copy, modifiers, repeat and key-code behavior. No class fields or layout change.

X11-generated key events explicitly supply NSProcessInfo.systemUptime. The caller's old hardcoded zero cannot stand in for a generated event timestamp once the public factory correctly preserves explicit zero.

`tools/build-keyboard-event-metadata-test` builds a public SDK fixture covering key-down and key-up with zero and fractional timestamps, numeric window numbers 0 and 73, and existing payload fields. It creates no application or window and posts no event.

## Evidence

The unchanged SDK binary passed all four factory controls on native macOS and with private AppKit candidate 37e710d0987a. Current canonical baseline 994abdc90de1 failed explicit-zero preservation, returning a generated uptime value. The earlier 163 baseline likewise failed, returning wall time. Both failures are distinct from the previously committed default-clock correction.

The unchanged DefaultEventTimestamps control passed its four convenience-constructor cases with the candidate, preserving the committed monotonic default clock and explicit mouse metadata. EventWake also passed delayed/default/custom/repeat/nested/drained controls with the private X11 candidate 3c651bef227f; loader records confirm both candidate providers. Actual Word keyboard input remains a separate parent-owned validation.

Cached baseline relinks are byte-exact AppKit994abdc90de1 and X112dd6ca8d23e4. Only NSEvent.m.o changes among 334 resolved AppKit objects; only X11Display.m.o changes among seven backend objects. Both slices retain all existing export names/flags, import names/flags and dependencies. All five x86_64 NSEvent offsets/56-byte class size and 15 X11Display offsets/136-byte class size are unchanged. The legacy i386 slices have no modern class/ivar metadata to inspect.

This is separate from the Foundation uptime correction and AppKit's default event clock. Correct metadata alone does not prove Word editing, activation or event routing.
