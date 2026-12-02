# Resolved-symbol display updates

Image callbacks continue resolving each symbol and environment. Successfully resolved immutable vector programs compare complete document geometry/configuration, ordered path/CGColor paint values, mode, resizing and actual bounds before assigning the display. Equal programs retain existing damage and avoid duplicate nil image assignments. Missing/invalid symbols, native/named image resources and pattern callbacks remain conservative.

Original foreground/hierarchy/palette/semantic colors are checked before layer-opacity conversion, as well as final paints. This matters because the current Onyx copy-with-alpha loses pattern callbacks: inspecting only its resulting color would misclassify mutable input. That separate renderer defect is not fixed here. Paths and colors use existing CoreGraphics value comparisons; current generic CFEqual routes these Darling objects through identity-based NSObject equality.

## Verification

An unchanged genuine Apple SDK client fails on the previous provider's first identical-symbol damage assertion and passes on the candidate. The existing SystemImage fixture now creates two small synthetic vector records and exercises stable updates, names, modes, foreground/palette/alpha changes, resizing, bounds, externally replaced native images, mutable bitmap representations and mutable pattern inputs. It verifies the first resizable layout changes the leaf from 8×8 to 64×64, lets the following callback observe settled geometry, then checks eight repeated stable updates. The settling callback's damage flag is deliberately not asserted. Existing constructor/equality/copy/lifecycle assertions remain. Synthetic records do not claim native SF Symbol fidelity.

A cached two-core/3GiB offline Debug SwiftPM build recompiles the changed file and relinks. All 4,675 SwiftUI and 1,834 Foundation export names/flags remain identical; Foundation bytes are unchanged. Existing import flags/dependencies are unchanged; CGColorGetPattern is the only added import and is exercised by the SDK control.

The pinned SDK 26.2 automatically links an unused SwiftUICore framework into these new SDK clients. They contain no bind/lazy-bind references to that framework. The pinned compiler's supported `-Xfrontend -disable-autolink-framework -Xfrontend SwiftUICore` option omits that unused link; Apple declarations and SDK module imports remain unchanged. The private provider SwiftUICore module is never on the client import path. Both old and new providers run the identical resulting client. This is a scoped client-link configuration, not runtime SwiftUICore implementation.

## Application limit

Word 16.113.4 launches with the private image provider and verified Frame, AppKit and Onyx candidates in the pomlet workspace. Its startup offer remains modal, and a three-second idle sample still measured roughly 100% of one core on the main thread. A normal WM_DELETE_WINDOW request reaches X11, but the modal flow remains; further callback/performer diagnosis is required before attributing that behavior. Document input/edit/save/reopen and prompt resize repaint remain unverified. No application CPU reduction or complete Word support is claimed.

Exact source/SDK build recipes, baseline/candidate logs, ABI/import audit, geometry diagnostic and application samples are retained in `/tmp/pomlet-session-redraw807/image-idle` and sibling directories. The candidate is a private override, not a global installation.
