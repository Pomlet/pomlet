# Keyboard event factory metadata

The public NSEvent keyboard factory preserves the supplied timestamp, including zero, and numeric window number. It reuses the existing keyboard initializer and its character-copy, modifiers, repeat and key-code behavior. No class fields or layout change.

X11-generated key events explicitly supply NSProcessInfo.systemUptime. The caller's old hardcoded zero cannot stand in for a generated event timestamp once the public factory correctly preserves explicit zero.

`tools/build-keyboard-event-metadata-test` builds the public SDK fixture `tests/appkit/KeyboardEventMetadata.m`, covering key-down and key-up with zero and fractional timestamps, numeric window numbers 0 and 73, and existing payload fields. It creates no application or window and posts no event.

## Evidence

The SDK binary passes all four factory controls on native macOS and Darling. A factory that ignores the explicit timestamp fails explicit-zero preservation, returning a generated uptime value or wall time.

DefaultEventTimestamps still passes its four convenience-constructor cases, preserving the monotonic default clock and explicit mouse metadata. EventWake also passes its delayed/default/custom/repeat/nested/drained controls with the X11 backend change.

Both slices retain all existing export names/flags, import names/flags and dependencies. All five x86_64 NSEvent offsets/56-byte class size and 15 X11Display offsets/136-byte class size are unchanged. The legacy i386 slices have no modern class/ivar metadata to inspect.

This is separate from the Foundation uptime correction and AppKit's default event clock. Correct metadata alone does not prove editing, activation or event routing.
