# NSView layer context ownership

A layered NSView owns a CALayerContext only while its layer has no immediate
parent view layer. Attaching an already layered view retires its old context
before transferring its layer into the parent's tree. Detachment reconnects the
layer as a standalone root; implicitly inherited backing layers without
`wantsLayer` are removed rather than acquiring an independent context.

Reconciliation reuses an existing root context, updates its root on layer
replacement, and retires it on nil replacement. Retirement clears the view's
reference before invalidation and release, so callbacks cannot see a stale
owned context. The accompanying QuartzCore lifecycle fix invalidates the timer,
drops stale drawable resources and preserves a layer's transferred ownership.
`CALayer._setContext:` continues to reset texture IDs during context transfer.

The SDK fixture `tests/appkit/LayerContextOwnership.m` is Linux-cross-compiled Objective-C. On native macOS its offscreen
window verifies both full red/green image tiles after attachment and root-layer
replacement. Native AppKit defers layer attachment until display; immediate
internal-context assertions are Darling-only (`POMLET_OWNED`). The owned fixture
checks attach, reparent, detach, nil replacement and retained root identity.
Without this change it fails because already layered children are not attached
to the parent layer. Separate QuartzCore FBO tests render both detached trees before
merging and verify both colors plus timer/context destruction.

The Xvfb capture uses a private window on its own display. The fixture opens
the window before assigning layered content because Darling's existing
`_createSubWindowWithFrame:` cannot create a drawable before the platform window
exists. Lazy drawable creation for content attached before orderFront remains a
separate gap. The Xvfb capture confirms one mapped 96×64 drawable but returns
black pixels; sharing IPC, disabling MIT-SHM and disabling animations did not
resolve that presentation gap, so the Xvfb pixel check is not claimed passing.
The independent native image and Darling FBO color tests pass.

Before this change, attached layers borrowed their parent context while
retaining their own contexts and black GL subwindows. With it, those overlay
subwindows are no longer created for attached children. Root drawable
placement is a separate concern.
