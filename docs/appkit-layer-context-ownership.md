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

The SDK fixture is Linux-cross-compiled Objective-C. On native macOS its offscreen
window verifies both full red/green image tiles after attachment and root-layer
replacement. Native AppKit defers layer attachment until display; immediate
internal-context assertions are Darling-only (`POMLET_OWNED`). The owned fixture
checks attach, reparent, detach, nil replacement and retained root identity.
The baseline fails because already layered children are not attached to the
parent layer. Separate QuartzCore FBO tests render both detached trees before
merging and verify both colors plus timer/context destruction.

The actual Xvfb capture uses a private window on DISPLAY=:97. The fixture opens
the window before assigning layered content because Darling's existing
`_createSubWindowWithFrame:` cannot create a drawable before the platform window
exists. Lazy drawable creation for content attached before orderFront remains a
separate gap. No user desktop windows are focused or moved. The owned Xvfb capture confirms
one mapped 96×64 drawable but currently returns black pixels. Sharing IPC,
disabling MIT-SHM and disabling animations did not resolve that presentation
gap; the Xvfb pixel check is not claimed passing. The independent native image
and Darling FBO color tests pass.

Actual Word718 showed attached layers borrowing their parent context while
retaining their own contexts and black GL subwindows. Word719 with this candidate
removed those overlays and reduced X child windows from 17 to 8. It still has an
independent root drawable placement issue and no readable document text; this
ownership change does not claim that the editor works.
