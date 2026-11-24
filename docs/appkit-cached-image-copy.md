# Cached image representation copy ownership

NSImageRep's copy implementation shallow-copies the object, then copies its
color-space name. NSCachedImageRep also owns a retained window and releases it
in dealloc. Its inherited copy previously copied the window pointer without
retaining it. Releasing the original could consequently destroy the backing
window while the copied representation still referenced it.

NSCachedImageRep now delegates copying to super, then retains the copied
representation's backing window. No fields, cache layout or drawing algorithm
change. Backing storage remains shared; independent pixel-storage copying is
not claimed.

CachedImageRepCopy is a Darling-only ownership fixture compiled with the native
SDK. Its tracked bitmap surface supplies the backing graphics context without
constructing a window. The original implementation destroys that surface while
the copy remains alive; the test fails before drawing through a freed pointer.
The candidate keeps the surface alive, renders actual red bitmap pixels after
the original is released, and destroys the surface once when the copy is released.
This tracking surface is not a native NSWindow oracle.

ImageHandlerLifetime is a separate native offscreen control. A global worker
creates drawing-handler images, retains them across creator pool drains, draws
and recolors a half-colored/half-transparent input, then verifies every pixel.
Sixteen cycles passed on native macOS and both the unchanged Darling baseline
and candidate with the complete Word provider insertion environment. The native
control does not initialize NSApplication or construct/show a window. Darling
requires main application initialization and run-loop service because its eager
cached-image path creates platform windows synchronously on the main thread.
All target window activity stayed on private Xvfb :97.

The AppKit candidate reconstructs the installed pattern-image ownership snapshot
exactly before replacing only NSCachedImageRep.m.o. All other 333 objects,
including the fixed NSColor_CGColor object, remain identical; all 3,496 public
exports remain unchanged. It is tested through a private framework override
whose Resources point to the existing canonical resources for backend discovery.
No central deployment or Word launch occurred during these owned gates.
The image-handler baseline did not reproduce Word745's crash, so the separate
copy defect is not claimed as its proven cause without the actual Word trace.
