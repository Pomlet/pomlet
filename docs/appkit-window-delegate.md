# NSWindow delegate lifetime

NSWindow.delegate uses Objective-C zeroing weak storage without changing its
ivar layout. Each callback loads one delegate snapshot before testing and
calling it. Delegate replacement removes the old notification registrations and
adds the new ones; window destruction removes scoped observations and unregisters
the weak slot.

With unretained storage, a queued platformWindowWillClose: can reach
performClose: after the delegate was deallocated, faulting at the first
respondsToSelector:windowShouldClose: call. The delayed performer already
retains the window target; this fix addresses the separate delegate lifetime.

## Verification

Build the public SDK fixture `tests/appkit/WindowDelegate.swift` with
`tools/build-window-delegate-test`. On macOS the builder runs it; Linux cross
builds produce the Mach-O executable for separate Darling verification. No test
window is ordered or made key.

The fixture checks delegate zeroing after a scoped autorelease pool, immediate
and delayed public performClose:, veto and approval, replacement and clearing
of close-notification observers, and window destruction before its delegate.
The last case closes the window and polls the public application event API to
allow Darling's existing retained-window maintenance to run. Unclosed windows
are retained by Darling's application window list until that maintenance; this
change does not redesign that policy.

Native macOS and Darling pass. Without weak storage, Darling fails the
weak-zero assertion before any dangling-message send. Export names and flags are
unchanged in both Mach-O slices.

A standard WM_DELETE_WINDOW request to a dialog runs the main-thread ordered
perform, platformWindowWillClose:, performClose:, close and orderOut: and
unmaps the dialog.
