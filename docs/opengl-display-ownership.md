# EGL display ownership

CGL contexts and native drawables retain their creating EGL display registration,
not a process-wide mutable display. X11 registrations hold a weak owner; each
live context/drawable holds a strong lease on that owner. A later thread-local
NSDisplay registration cannot replace the display used by existing handles.

The backend creates lazy contexts from their drawable's registration, rejects
cross-display attachment, and binds the OpenGL client API on the creating thread.
Current-context TLS changes only after successful native make-current. Both
pthread key creation results are checked against the pinned fixed-array TSD API.

Explicit platform-window invalidation removes membership from the creating
display's dictionary, retires native handles, destroys the X window and releases
its display owner last. Registration alone has no owner retain cycle. At native
owner deallocation, CGLCloseNativeDisplay terminates the owned EGL display only
after its handle leases retire, before closing the X connection. Unregister only
retires selection; borrowed registrations never terminate their display.

## Evidence

The baseline unmapped 16×16 control succeeds before a worker registers display B.
After registration, CGL incorrectly reports success while EGL returns BAD_CONTEXT
and BAD_SURFACE for display A; original A handles still work directly in EGL.
The candidate passes that same control. OwnerLifetime passes owner teardown,
weak ownership, cross-thread sharing, A-drawable context creation while B is
selected, mismatch rejection, and live-lease close rejection. X11OwnerCycle passes
original-display dictionary removal and repeated invalidation with an unmapped
platform window. Its NSApp is initialized first: NSApplication intentionally
retains its own display, so the destruction assertion tests a separate display.

The verified pair is OpenGL
`c9a23b6f6053b4a5853487cee8c682555489c11df359dce81f4431b75179f974`
and X11 backend
`cdc93c46b6c002c7b78509ce06e710d7c59cea7591f548b23c0b2cf59eed52e7`.
Word 16.113.1 also rendered nonblack document content after growth and shrinkage.
These tests establish presentation ownership, not successful editing/save/reopen.

The sources in tests/opengl-owned are Darling-only controls, not native AppKit
parity fixtures. They do not map windows, order them, change focus or post input.
Their direct native wrapper imports require `-Wl,-no_fixup_chains` with the pinned
Darling stub resolver. Use the declared private CGLNativeDisplay.h, genuine native
EGL/X11 libraries, and the Darling ObjC headers for the weak-owner controls.

Build with `tools/build-opengl-display-ownership-tests`, using the compiler and
SDK settings in [Darwin Swift builds](darwin-swift-builds.md). The OpenGL link
input must contain the new ownership APIs; `POMLET_OPENGL_LIBRARY` can select a
rebuilt provider instead of the default cached build. Run the resulting controls
in Darling with the matching OpenGL and X11 backend providers.

## Failure limits

Failed native retirement preserves its owner lease rather than closing a live
connection. Void destructor callers that discard a failed handle can leak it;
this slice does not add a recovery queue. Native contexts must be unbound on all
threads before destruction. A rejected native-display close preserves the X
connection. TLS setter rollback failure under external key/native corruption is
not claimed recoverable. Apple-only private ABI compatibility is not claimed.
