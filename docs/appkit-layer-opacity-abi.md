# NSView alpha and CALayer opacity ABI

The SDK exposes CALayer.opacity as float. NSView alpha remains CGFloat. Recompiling NSView against the corrected CALayer header emits the required double-to-float conversion for its setOpacity call on x86_64. No production NSView source change is needed.

`tests/appkit/ViewLayerOpacity.swift` is a genuine SDK fixture: a layer-backed NSView receives alpha 0.5, 1, 0, 0.25, 1, and its retained layer reports exactly the same values through the SDK float getter and KVC NSNumber.doubleValue. It passes natively and on Darling with the corrected QuartzCore plus rebuilt AppKit. AppKit built against the old header fails at alpha 0.5 with the corrected QuartzCore, observing layer opacity 0 through both getters.

Isolated fixture frameworks need their Resources and Versions/Current links so backend discovery works; the test uses a virtual X display and opens no user windows.
