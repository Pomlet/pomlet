# Hosting controller sizing

`NSHostingController` publishes the SDK sizing flags (`minSize = 1`, `intrinsicContentSize = 2`, `maxSize = 4`, `preferredContentSize = 16`, `standardBounds = 7`) and defaults to `standardBounds`. Its initial backing view has a zero frame, matching the native offscreen control.

`sizeThatFits(in:)` measures the existing root through the same mounted content measurement used by layout. A mounted AppKit view with no custom measurement uses each valid intrinsic dimension as a minimum for the offered dimension; an unavailable intrinsic dimension uses the offered dimension or the native ideal fallback of 10. A genuine `EmptyView` root accepts offered dimensions and has a 10-by-10 ideal size. An unsupported root with no mount receives no empty-root fallback.

The backing view exposes ideal `intrinsicContentSize` when the intrinsic flag is enabled. `fittingSize` exposes the ideal when either the intrinsic or preferred flag is enabled. Otherwise these getters return AppKit's no-intrinsic-metric sentinel and zero fitting size respectively. Root and option updates invalidate intrinsic sizing. The measurement closure weakly references the controller.

## Scope

This change supplies measurements and flags. It does not enforce the min/max flags through Auto Layout constraints or propagate a window minimum. The preferred flag affects fitting measurement; the shared AppKit `NSViewController.preferredContentSize` API and controller-level preferred-size publication remain a separate feature. Infinite proposals and advanced AppKit compression priorities are not covered by this fixture.

## Evidence

The native public SDK control reports:

- An authored minimum of 1064-by-810 returns 1064-by-943 for an offered 525-by-943 rectangle.
- A flexible root with minimum 40-by-20, ideal 70-by-30 and maximum 100-by-50 exposes the ideal and clamps finite offered dimensions.
- A fixed root updates its ideal from 80-by-30 to 140-by-60 when `rootView` changes.
- A representable with intrinsic size 73-by-19 reports 73-by-19 for zero, 73-by-23 for 17-by-23, and 525-by-943 for 525-by-943.
- `EmptyView` exposes ideal 10-by-10 and preserves the explicit offered size.

Word774's pinned read-only policy snapshot identified an actual authored `minWidth = 1064` and `minHeight = 810` at its first 525-to-1064 popup expansion. A reversible compositor resize to 1064-by-850 brought that wrapper back to x=0; after asynchronous repaint the popup used the whole surface. This excludes a Text wrapping clamp as the explanation for that first expansion. It does not prove editing, saving, or complete popup behavior.

Build the unchanged public SDK fixture with:

```nu
./tools/build-hosting-sizing-test /tmp/pomlet-hosting-sizing
```

The exact managed SDK fixture passed on native macOS. Previous-provider and candidate-provider Darling gates are pending in the review package. Provider promotion and real Word verification are separate steps.

The unchanged public SDK fixture passes natively and on the candidate provider
(14e4223d). The previous provider (edb23354) fails before main because the exact
public sizeThatFits dispatch thunk is absent. The candidate preserves all 3795
previous export names/flags and adds 12 hosting sizing API exports. The existing
hosting-root flag/order/opaque bitmap and content-shape group geometry/identity
fixtures also pass unchanged against this candidate. Real Word verification
remains pending at this API checkpoint.

## Word775 checkpoint

The promoted 14e4223d provider launched the owned Word 16.113.26091740 document
and marketing popup on DISPLAY=:0 in the pomlet workspace. The upright document
paragraph remains visible; no uncaught exception was observed. The enclosing
popup still tiles to 525 pixels, and an explicit compositor resize to 1064x850
again centers its headline/card. The API correction does not automatically
propagate a minimum through Word's scroll view/window. The popup remains
incomplete and editing/save/reopen remain unproven. The owned document is
unchanged (918 bytes, SHA256 f090ffdd34278b0b7c899dd6b4c7d94c798d0a9120ab4cb1a3c8bcc62b3ecedc).

The bounded asset observer completed with 59 original fallbacks, 32 copies,
three representation selections and no read errors/retirements; the parent's
SIGINT cleanly detached it. Actual resource/bundle digests identify the initial
missing source representation as a 20x20 GA8 atlas-linked catalog rendition,
whose 156x156 atlas uses compression 11. Existing libcar lacks that link/codec
support; decoded pixels and whole-ribbon attribution remain unproven. The
later two selections use generated caches, not nil representations.
