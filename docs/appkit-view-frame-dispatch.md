# NSView frame setter dispatch

NSView.setFrame now calls the receiver's setFrameOrigin followed by setFrameSize,
once each, including unchanged requests. Base origin/size setters use the existing
geometry mutator through a private helper, avoiding recursion while preserving
subclass hooks. Automatic children resize only when bounds size changes and
autoresizesSubviews is enabled.

A private scoped flag suppresses the intermediate origin notification when the
requested size changes. Child resizing/notifications then precede the final parent
size notification. Origin-only notifications remain inside the origin setter. The
public postsFrameChangedNotifications property is untouched. The suppression flag
is restored in finally when a subclass throws.

## Evidence

The owned Word view tree had ASInternalRootView sized 1511x751 but its manually managed
ASInternalScrollContainerView remained 976x855. The custom root implements both frame and
size setters; Darling's previous direct frame mutation skipped the size override.
The skipped native subclass hook can leave manual dependent sizing stale. This
is a reusable NSView correction with no Word-specific dispatch.

The owned Word771 application snapshot after deployment confirms WDFlipView,
ASInternalRootView, ASInternalScrollContainerView and ASInternalScrollView all have
matching 976x751 frame, bounds and backing-layer bounds. The previous Word770
snapshot had root 1511x751 but scroll container/view 976x855. Window widths differ
between the observations; the meaningful result is that each managed scroll view
now matches its current root, clearing the stale-size mismatch.

The owned Word771 capture shows an upright paragraph near the top of a tall visible
page, replacing the previous approximately 115-pixel-tall page fragment. The
subscription banner and scrollbar also render. This establishes the affected
resize/rendering workflow; editing, saving and complete ribbon rendering remain
unverified.

The numeric snapshots and validation are recorded in the session artifacts
`word770-deep.json`, `word771-deep.json` and
`frame-application-validation.json`; the visual artifact is the owned Word771
`document-live.png`. Frame dispatch is committed in Cocotron a37ce1d1 and root
8c2c77c16; the combined application run uses root c7d3cab20.

`tools/build-view-frame-dispatch-test OUTPUT` builds two public SDK fixtures.
The normal client verifies native origin/size order, initializer behavior,
notifications, enabled/disabled autoresizing, manual dependent-child sizing,
mixed growth/shrink (976x855 to 1511x751), origin-only/unchanged requests and
caller-disabled notifications. The recovery client retains those checks plus throwing-origin recovery. Both target clients
must pass; native verification runs the normal client offscreen only.

Native observations show stale notification suppression after an exception during
the origin phase. Target recovery deliberately provides exception-safe restoration
rather than reproducing that native quirk; this assertion is retained in the
separate recovery client. No native GUI or desktop capture is used.

## Binary compatibility review

The x86_64 candidate preserves all 57 existing NSView ivar offsets. The appended
private BOOL is at offset 554; class_ro instanceSize changes from 554 to 555,
while pointer-rounded allocation remains 560 bytes. This is an ordinary
nonfragile Objective-C base-class ivar addition, not an unchanged literal size.
The public SDK subclass fixture and existing ViewLayerFlip regression pass.
The i386 slice preserves its export names/flags but contains no modern NSView
ivar/class_ro metadata; that slice does not prove the x86_64 layout result.

Only NSView.m.o changes among the 335 cached AppKit objects. Both slices preserve
all existing export names and flags; the only added x86_64 export is the private
BOOL ivar. The cached baseline relinks exactly to its deployed SHA256.
The updated normal and recovery clients pass in Darling, including mixed resize
and shrink cases; the unchanged baseline fails subclass dispatch. Native normal
notification/order behavior also passes.
