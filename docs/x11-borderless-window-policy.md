# Borderless X11 window management

Borderless normal, dialog and utility windows now use window-manager management
with `_MOTIF_WM_HINTS` decorations disabled. Only borderless `NSMenuWindow` and
`NSPopUpWindow` retain override-redirect. The existing modal/panel/window-type
selection, state hints, size hints and backing behavior are unchanged. This is a
generic policy; it has no application-name conditions or workspace-rule changes.

A native X11/EGL twin-close control reproduced the compositor's
580-pixel rollback without Darling. The same control with managed, undecorated
normal windows completed grow/shrink correctly. An initial asynchronous geometry
query could still see the old size; the subsequent swap saw the requested size.
This supports the policy distinction rather than an XSync ordering workaround.

`tools/build-x11-size-hints-tests OUTPUT_DIRECTORY` also builds
`X11WindowPolicy-owned-test`. Its hidden, unordered windows verify actual X11
attributes, window-type atoms and Motif decorations for normal, utility, dialog,
menu, popup and titled styles. The old backend fails the normal-window
override-redirect check; the managed policy passes all seven cases with
map_state zero. The builder rejects native verification: these are Darling
backend component fixtures, not Cocoa lifecycle controls.

Component success does not prove mapped repaint. In a mapped grow/shrink run,
initial, grow, shrink and exposure pixels matched for an unconstrained window,
and initial/grow/shrink matched for a constrained one; constrained exposure did
not complete within a 35-second watchdog, so full repaint remains unproven.
