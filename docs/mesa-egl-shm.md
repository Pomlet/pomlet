# Mesa EGL across IPC namespaces

Darling's application IPC namespace differs from its container init namespace.
Mesa 26.0.8's X11 software EGL loader only probes MIT-SHM availability. A later
checked segment attachment can fail across namespaces; its void image callback
then abandons the frame. Public eglSwapBuffers still reports success. The
installed package is Ubuntu 26.04's 26.0.8-1ubuntu0.3; the patch also raises its X11
swrast loader to version 6, which 26.3.1 already declares.

The patch uses the existing CPU PutImage2 path after checked attachment failure,
with the supplied legacy source byte offset and row stride. A second patch
refreshes the surface size on every geometry query, because PutImage2 clamps
uploads to it and it was only set at creation. An atomic flag on
the display avoids repeated rejected attachments without changing callback
pointers. Get uses loader version 6's unsigned-char boolean getImageShm2 result:
false selects Gallium's existing mapped-resource GetImage fallback, implemented
through GetImage2. The legacy Get callback remains populated because matching
Gallium checks it before the version 6 callback. The successful SHM path remains
unchanged. No GL readback presentation pipeline or IPC isolation change is added.

## Build

Use a fresh output directory on Linux with Meson 1.4 or newer, Ninja, GCC/G++,
Python Mako/packaging, flex/bison and development packages for X11/XCB
(DRI2/DRI3/present/randr/sync/shm), xshmfence, DRM, GLVND, expat and zlib.
Build dependencies belong in an isolated container; the tool does not install
packages. A 3 GiB capped build with two compiler jobs was verified.

```nu
with-env {POMLET_MESA_SOURCE_CACHE: "/tmp/mesa-source-cache", POMLET_MESA_TEST_CALLBACKS: "1"} {
    ./tools/build-mesa-egl-compat /tmp/mesa-egl-build
}
```

POMLET_MESON selects an existing Meson executable. POMLET_MESA_GALLIUM selects a
copied native Gallium library when building in an isolated container. Both its
soname and SHA256 must match the pinned Ubuntu x86-64 library. The source
archives and Ubuntu patch archive are checksum verified; Ubuntu's seven patches
are applied before the compatibility patch. Archives and binaries are not
tracked. Source archives may be reused offline through the explicit cache path.

The separate build-only Meson option pomlet-existing-gallium links the existing
Gallium library. Only the EGL frontend and its small utility/loader dependencies
are built; llvmpipe/LLVM are retained from the installed library. The output
includes libEGL_mesa.so.0, vendor.json and an input/output manifest. This recipe
builds X11/XCB/surfaceless EGL; Wayland and other platforms are outside its scope.
Different Mesa versions or Gallium builds require renewed ABI verification.

## Native selection and evidence

Select the candidate using GLVND's __EGL_VENDOR_LIBRARY_FILENAMES. The JSON
library_path must be an absolute Linux path visible to the native ELF loader,
for example /prefix/private/var/pomlet-tests/mesa-egl/libEGL_mesa.so.0 inside
Darling's container. A Darwin framework search path does not select native Mesa.
Verify the actual application's /proc/PID/maps and library hash, rather than
assuming the environment selected it.

The exact tool recipe built successfully, retaining Gallium SHA256
e37486422ecafdad74fb05bbcdcfc35300241a5f46e72b63ca442d4e0c0cca8b.
Its EGL output SHA256 was
7599918e99b8756a3d046cdfc5774a3c2fd664f2d2aae7c6b3be4b7deccd1d68.
A fresh Darling application mapped that private candidate. Against an unchanged
MIT-SHM-enabled Xvfb in a different IPC namespace, actual X pixels changed from
black to 256 red and 256 green after one CGL flush. The stock provider stays
black; sharing the application's actual IPC namespace or disabling server
MIT-SHM also restores pixels. Container-init sharing alone does not suffice.
GL_FRONT readback remains black even when X pixels are visible and is therefore
not used as the presentation oracle for this EGL path.

LayerPresentation.m creates an independent real CALayerContext and X11
subwindow so pending NSView bitmap drawing cannot overwrite its image tiles.
Run it only on a private Xvfb. It waits for
/private/tmp/pomlet-presentation-flush before swapping and
/private/tmp/pomlet-presentation-finish before cleanup, allowing actual X capture
before and after. capture-presentation.py accepts the private display and output
JSON path; --expect-colors checks one GL child and both exact color counts.
POMLET_X11_LIBRARY may select an existing native X11 library on hosts without
a default loader path. The Objective-C fixture must link the built QuartzCore library and its existing
private CALayerContext/CGSubWindow headers in addition to public SDK frameworks.

X11ShmCallbacks.c includes the actual patched callback source and links the
built EGL objects. The optional builder compiles it with exactly the Meson
flags. Run the resulting native executable with DISPLAY pointing to a private
Xvfb. It verifies rejected-attachment Get/Put fallback, repeated failure,
nonzero x/y, source byte offset 20, source stride 44, destination stride 52,
padding preservation and untouched outside pixels. A deliberately invalid SHM
ID guarantees rejection without relying on segment-ID reuse; the separate
presentation gate exercises genuine cross-namespace segment failure.

Normal AppKit presentation still needs to flush its rendered layer root; that
is a separate lifecycle correction. This dependency patch only repairs the
native X11 image transfer when SHM cannot be attached.
