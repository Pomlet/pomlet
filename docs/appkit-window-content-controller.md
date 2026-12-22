# NSWindow content view controller

NSWindow and inherited NSPanel expose the retained contentViewController
property. Assigning a controller stores it before lazy view loading, sizes the
window content to that view and installs it through public setContentView.
The previous controller stays alive until the replacement view is installed.
Assigning the same controller does nothing; setting its same view directly keeps
the controller. Explicitly replacing or clearing the content view clears the
controller. Clearing the controller installs a fresh blank view at the current
content frame without changing window size.

The setter conditionally fits the installed view to its requested size if the
existing content view's autoresizing mask left its old size unchanged during
window resizing. Existing direct setContentView geometry policy is preserved.
No appearance events are invented; current window visibility dispatch owns them.

## Proof and limits

The offscreen native SDK control verifies lazy load/viewDidLoad/setContentView
ordering, controller getter identity during load, strong ownership after caller
release, same-controller and same-view behavior, explicit view replacement,
clearing, requested view size, and inherited titled NSPanel behavior. Ownership
checks drain scoped autorelease pools before testing controller destruction.
The window is publicly closed before release. A retained panel in Darling's
NSApplication registry is released by bounded public nextEventMatchingMask calls
with mask0 and distantPast deadline, after the pool drains. The fixture verifies
the panel dealloc marker and controller destruction; it does not clear the
controller to hide window retention. No GUI ordering or native desktop capture
is used.

`tools/build-window-content-controller-test OUTPUT` builds this public SDK
client from `tests/appkit/WindowContentController.m`. Native control passes; a
Darling AppKit without the property raises an unrecognized-selector exception
for contentViewController. The corrected provider passes the same client,
including actual panel and controller destruction after bounded public
maintenance. This API alone does not establish correct panel layout.

The private strong ivar is appended to the end of NSWindow's existing storage.
All 80 prior NSWindow ivar offsets are unchanged; the owned controller is
appended at offset 536 and class_ro instanceSize grows 536 to 544. Both Mach-O
slices preserve all prior export names and flags, with only the new x86_64
controller ivar export added.
