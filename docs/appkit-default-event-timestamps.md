# Default event timestamps

Darling's base NSEvent initializer now obtains its default timestamp from the
public NSProcessInfo.systemUptime API. The Foundation clock prerequisite uses
Mach absolute time. Mouse, keyboard, scroll and base tracking convenience
construction therefore share the same monotonic domain as application timing.

Explicit mouse and enter/exit factories retain supplied timestamps and metadata.
This change does not modify the public keyboard factory or X11 callers; their
explicit timestamp behavior requires a separate correction. No event fields or
public API are added.

DefaultEventTimestamps is a Darling-owned CLI fixture with no window or input.
Its existing convenience-selector declarations are test-only, not a claim of
native private-constructor compatibility. Four default constructors must fall
inside before/after Mach-time brackets with one-microsecond tolerance, preserving
location, modifiers, mouse deltas/count, copied keyboard characters/repeat/code
and scroll delta. Explicit mouse timestamp 1234.125, event number/pressure and
explicit enter/exit timestamp 0 with tracking metadata remain unchanged.

The previous AppKit fails the first bracket with a 2001-epoch timestamp near
813435060 instead of monotonic 249793. The corrected provider passes all four
brackets and explicit controls with the verified Foundation systemUptime fix.
Public native NSProcessInfo/Mach and cached SDK CG timestamp evidence are
separate controls, not native convenience/private-wrapper parity claims.

Use tools/build-default-event-timestamps-test in build or build-tests mode with
the existing Darwin compiler configuration. The builder defaults to build on
both hosts, rejects native verify mode and never executes the owned constructors
on macOS. Run DefaultEventTimestamps-owned-test separately in Darling. Scope is
the shared default initializer; broader backend timestamp coherence is pending.
