# NSWindow delegate lifetime

NSWindow.delegate now uses Objective-C zeroing weak storage without changing
its ivar layout. Each callback loads one delegate snapshot before testing and
calling it. Delegate replacement removes the old notification registrations and
adds the new ones; window destruction removes scoped observations and unregisters
the weak slot.

Word's queued platformWindowWillClose: reached performClose: with a deallocated
window delegate. The faulting receiver was the delegate, at the first
respondsToSelector:windowShouldClose: call. The delayed performer retained the
window target; this fix addresses the separate delegate lifetime.

## Verification

Build the untouched public SDK fixture with `tools/build-window-delegate-test`.
On macOS the builder runs it; Linux cross builds produce the Mach-O executable
for separate Darling verification. No test window is ordered or made key.

The fixture checks delegate zeroing after a scoped autorelease pool, immediate
and delayed public performClose:, veto and approval, replacement and clearing
of close-notification observers, and window destruction before its delegate.
The last case closes the window and polls the public application event API to
allow Darling's existing retained-window maintenance to run. Unclosed windows
are retained by Darling's application window list until that maintenance; this
change does not redesign that policy.

Native macOS and the scratch AppKit candidate pass. The unchanged Darling
baseline fails the weak-zero assertion before any dangling-message send.
The candidate changes only NSWindow.m.o; the other 334 objects in the 335-object snapshot
are preserved. Export names and flags are unchanged in both Mach-O slices
(3496 x86_64 and 1536 i386 symbols). Actual Word close verification is recorded below.

## Actual Word close

Word 16.113.1 run 770 received a standard WM_DELETE_WINDOW request targeting
only its startup dialog. A bounded observer of the pinned AppKit and Foundation
providers confirmed main-thread ordered-perform queue and delivery, followed by
platformWindowWillClose:, performClose:, close and orderOut: returning normally.
The delegate and window controller were nil; neither the delegate nor window
implemented a close veto, and the modal stack was empty. The dialog became
unmapped while the owned document stayed visible with its upright paragraph.

This satisfies the deployed close gate for the earlier dangling-delegate fault.
It does not establish editing, saving or reopening, and much of the document
window's surrounding UI remains blank. Scratch evidence is retained under
`/tmp/pomlet-session-word771-window-events/validation.json`.
