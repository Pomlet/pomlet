# Cached image representation copy ownership

NSImageRep's copy implementation shallow-copies the object, then copies its
color-space name. NSCachedImageRep also owns a retained window and releases it
in dealloc. Its inherited copy previously copied the window pointer without
retaining it. Releasing the original could consequently destroy the backing
window while the copied representation still referenced it.

NSCachedImageRep delegates copying to super, then retains the copied
representation's backing window. No fields, cache layout or drawing algorithm
change. Backing storage remains shared; independent pixel-storage copying is
not claimed.

`tests/appkit/CachedImageRepCopy.m` is a Darling-only ownership fixture compiled
with the native SDK. Its tracked bitmap surface supplies the backing graphics
context without constructing a window. The original implementation destroys
that surface while the copy remains alive; the test fails before drawing
through a freed pointer. The corrected provider keeps the surface alive, renders
actual red bitmap pixels after the original is released, and destroys the
surface once when the copy is released. This tracking surface is not a native
NSWindow oracle.

`tests/appkit/ImageHandlerLifetime.m` is a separate native offscreen control. A
global worker creates drawing-handler images, retains them across creator pool
drains, draws and recolors a half-colored/half-transparent input, then verifies
every pixel. Sixteen cycles pass on native macOS and on Darling both before and
after this change. The native control does not initialize NSApplication or
construct/show a window. Darling requires main application initialization and
run-loop service because its eager cached-image path creates platform windows
synchronously on the main thread. Run it on a private X display.

All public AppKit exports remain unchanged. A drawing-handler image crash
observed in an application was not reproduced by ImageHandlerLifetime, so this
copy defect is not claimed as its cause.
