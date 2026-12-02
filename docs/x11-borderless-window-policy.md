# Borderless X11 window management

Borderless normal, dialog and utility windows now use window-manager management
with `_MOTIF_WM_HINTS` decorations disabled. Only borderless `NSMenuWindow` and
`NSPopUpWindow` retain override-redirect. The existing modal/panel/window-type
selection, state hints, size hints and backing behavior are unchanged. This is a
generic policy; it has no application-name conditions or workspace-rule changes.

A parent-owned native X11/EGL twin-close control reproduced the compositor's
580-pixel rollback without Darling. The same control with managed, undecorated
normal windows completed grow/shrink correctly. An initial asynchronous geometry
query could still see the old size; the subsequent swap saw the requested size.
This supports the policy distinction rather than an XSync ordering workaround.

`tools/build-x11-size-hints-tests OUTPUT_DIRECTORY` also builds
`X11WindowPolicy-owned-test`. Its hidden, unordered windows verify actual X11
attributes, window-type atoms and Motif decorations for normal, utility, dialog,
menu, popup and titled styles. The old backend fails the normal-window
override-redirect check; the candidate passes all seven cases with map_state zero.
The builder rejects native verification: these are Darling backend component
fixtures, not Cocoa lifecycle controls. No Mac application/window controls run.

The baseline cache relinks exactly to `5ba38ea085ab10878991c7c939b2436e4e2255b1c900b12ab32d8ff4a662b435`.
Candidate `a6a2b96e109bf8b61f7084b45cb25037bb52c78fc8a4dfbe634be5993144ee1a`
changes only X11Window among seven objects. Both slices preserve exports, import
flags and dependencies; x64 retains all 19 ivar offsets and its 176-byte instance
size. Legacy i386 lacks this class metadata, so no i386 class-layout claim is made.

Private framework staging preserves AppKit `276dcb49…` and all 51 resource files
except the backend. The installed backend was still `3c651bef…`, distinct from the
committed size-hint baseline used for the candidate. Loader records pin the
actual private before/candidate backend for component results. The unchanged
mapped PopupRepaint is a separate parent-owned gate; component success alone
does not prove mapped repaint or complete Word behavior.

Parent mapped evidence: all initial, grow, shrink and exposure comparisons in the
unconstrained case matched fresh pixels; constrained initial/grow/shrink also
matched in the observed run. Windows remained managed and in pomlet. The original
35-second watchdog prevented final constrained exposure completion, including a
rerun without heavy monitoring. Full repaint and Word readiness remain unproved.
