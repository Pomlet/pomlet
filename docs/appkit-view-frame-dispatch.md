# NSView frame setter dispatch

NSView.setFrame calls the receiver's setFrameOrigin followed by setFrameSize,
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

A custom root view that implements both frame and size setters and manually
sizes a dependent scroll container depends on setFrame reaching the size
override. Darling's previous direct frame mutation skipped it, leaving the
dependent views at a stale size (for example root 1511x751, container 976x855).
With dispatch, each managed scroll view matches its current root.

`tools/build-view-frame-dispatch-test OUTPUT` builds two public SDK fixtures from
`tests/appkit/ViewFrameDispatch.m`. The normal client verifies native
origin/size order, initializer behavior, notifications, enabled/disabled
autoresizing, manual dependent-child sizing, mixed growth/shrink (976x855 to
1511x751), origin-only/unchanged requests and caller-disabled notifications. The
recovery client retains those checks plus throwing-origin recovery. Both Darling
clients must pass; native verification runs the normal client offscreen only.
Without dispatch, Darling fails the subclass-dispatch checks.

Native observations show stale notification suppression after an exception during
the origin phase. Darling deliberately provides exception-safe restoration
rather than reproducing that native behavior; this assertion is retained in the
separate recovery client. No native GUI or desktop capture is used.

## Binary compatibility review

The x86_64 build preserves all 57 existing NSView ivar offsets. The appended
private BOOL is at offset 554; class_ro instanceSize changes from 554 to 555,
while pointer-rounded allocation remains 560 bytes. This is an ordinary
nonfragile Objective-C base-class ivar addition, not an unchanged literal size.
The public SDK subclass fixture and existing ViewLayerFlip regression pass.
The i386 slice preserves its export names/flags but contains no modern NSView
ivar/class_ro metadata; that slice does not prove the x86_64 layout result.
Both slices preserve all existing export names and flags; the only added x86_64
export is the private BOOL ivar.
