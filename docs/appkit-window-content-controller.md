# NSWindow content view controller

NSWindow and inherited NSPanel now expose the retained contentViewController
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

`tools/build-window-content-controller-test OUTPUT` builds the same public SDK
client. Native control passes; the unchanged Darling baseline raises an
unrecognized-selector exception for contentViewController. The candidate passes the same revised SDK client, including actual panel and
controller destruction after bounded public maintenance. Actual Word save
workflow remains pending; this API alone does not prove editing or saving.

The private strong ivar is appended to the end of NSWindow's existing storage.
The provider review confirms all 80 prior NSWindow ivar offsets unchanged;
the owned controller is appended at offset 536 and class_ro instanceSize grows
536 to 544. Both Mach-O slices preserve all prior export names and flags, with
only the new x86_64 controller ivar export added. The candidate SHA256 begins
623f8e98; its exact source and artifact hashes are recorded in the frozen
session manifest. Only NSWindow.m.o changes among 335 cached AppKit objects,
with 334 unchanged. No NSView, delegate, image or unrelated source changes are
included.

## Word 16.113.26091740

The canonical AppKit candidate
`623f8e98b9a133e6861469c6532e9a9bd4b3dbcc7f894188593ecbd92ff80e66`
launched Word772 on DISPLAY=:0 in the pomlet desktop workspace. The owned document
continued displaying its upright paragraph and full page. Targeted input reached
the same save-triggered Word panel that previously raised the missing
NSPanel.setContentViewController exception. The new panel appeared and Word stayed
alive without that exception; desktop focus remained unchanged.

This proves the observed panel creation crash is fixed. It does not prove editing
or saving: the owned 918-byte document remained unchanged and the test marker was
absent. The panel contains visibly clipped marketing content, leaving further
layout and workflow work. Runtime remains limited to CPU0-1 and8GiB combined
memory/swap.
