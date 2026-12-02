# Continue existing animations after context adoption

CALayer context transfer preserves animation keys and their original begin
values. When the context actually changes to a nonnil owner, it now finishes
binding the descendants and asks that existing owner to start its timer if this
layer already has animations. The owner's timer API is idempotent; this change
does not allocate a context, reset animation epochs, change runloop modes or
restart an explicitly invalidated timer during a same-context binding.

Native macOS preserves animation keys, duration and begin values across layer
reparenting; the public SDK control checks only that preservation contract. The
owned Darling fixture reuses the real NSView context retirement/adoption path.
Its animated child starts with a valid standalone timer. Joining a layered
parent invalidates that old timer and borrows the parent's existing context.
The baseline preserves the animation but never starts the new owner's timer.
Even while pumping the default runloop, it records zero ticks and unchanged
blue X pixels after the fade deadline. The candidate advances from faded red
onto blue to exactly 256 red and 256 blue pixels in its one mapped drawable.
The recorded run observed zero old ticks and 75 new ticks.

Negative controls cover unanimated transfer and rebinding the same animated
context after explicit invalidation: neither creates/restarts a timer. Detaching
an animated child creates its independent root timer without changing its epoch;
disabling layering then invalidates that timer.

This is a standalone compatibility gap. Word729 spent almost eight minutes in
startup measurement before its event loop began servicing timers. The owned
transfer result does not establish the cause of that startup delay.

## Run the owned gate

Compile `tests/appkit/LayerAnimationAdoption.m` with the configured Linux Darwin
SDK clang, linking AppKit, QuartzCore and CoreGraphics, as described by the
existing SDK fixture build instructions. Install it as
`/private/var/pomlet-tests/layer-animation-adoption/AnimationAdoption` in the owned
prefix. Isolated AppKit/QuartzCore frameworks and resource links belong under
its `candidate` directory. The private 24-bit X server must share the actual
Darling application's IPC namespace, or have MIT-SHM disabled.

Run from Nushell against the existing owned container:

```nu
let prefix = (podman volume inspect pomlet-darling-prefix | from json | get 0.Mountpoint)
python3 tests/appkit/layer_animation_adoption.py --prefix $prefix --display :100 --evidence-dir /tmp/pomlet-adoption-evidence -- podman exec pomlet-darling-baseline sh -lc 'DPREFIX=/prefix DARLING_NOOVERLAYFS=1 darling shell /usr/bin/env DISPLAY=:100 DYLD_FORCE_FLAT_NAMESPACE=1 DYLD_FRAMEWORK_PATH=/private/var/pomlet-tests/layer-animation-adoption/candidate /private/var/pomlet-tests/layer-animation-adoption/AnimationAdoption'
```

The runner reuses the existing X capture helper with this fixture's window
name. Prefix, display, evidence directory and the trailing launch command are
parameters; `--fixture-log` supports an existing redirecting launcher and
`--x11-library` supports an explicit library path. Framework/fixture provisioning
and starting the private X server are external prerequisites. No fixture flush
or forced redraw is used to advance the adopted animation.

Use `--expect-stale` and the unchanged `before` framework directory for the
baseline: it must exit 21, record newTicks=0 and retain identical X pixels. The
candidate must exit 0, preserve its epoch/ownership controls and reach the exact
red/blue pixels. Evidence files retain initial/progress pixel reports and logs.

`tests/quartzcore-sdk/AnimationReparentPreservation.m` is the separate native
public animation-metadata control. It opens no window and can be executed on the
reference Mac after Linux SDK compilation.
