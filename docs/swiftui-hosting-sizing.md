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

An authored flexible frame with `minWidth = 1064` and `minHeight = 810` inside a window tiled to 525 pixels overflows its root; resizing the window to 1064-by-850 places that wrapper at x=0. Exposing the sizing measurement does not by itself propagate the minimum to an enclosing scroll view or window.

Build the unchanged public SDK fixture with:

```nu
./tools/build-hosting-sizing-test OUTPUT
```

The fixture passes on native macOS and on Darling. A provider without this change fails before `main` because the public `sizeThatFits(in:)` dispatch thunk is absent.
