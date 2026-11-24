# NSView alpha and CALayer opacity ABI

The SDK exposes CALayer.opacity as float. NSView alpha remains CGFloat. Recompiling NSView against the corrected CALayer header emits the required double-to-float conversion for its setOpacity call on x86_64. No production NSView source change is needed.

`tests/appkit/ViewLayerOpacity.swift` is a genuine SDK fixture: a layer-backed NSView receives alpha0.5,1,0,0.25,1, and its retained layer reports exactly the same values through the SDK float getter and KVC NSNumber.doubleValue. It passes natively and on Darling with the corrected QuartzCore plus rebuilt AppKit. The old AppKit with the corrected QuartzCore fails at alpha0.5, observing layer0 through both getters.

The rebuild preserves every current AppKit object except NSView. Layer metadata diagnostics are rebuilt separately against the same corrected header and are not production binaries. Isolated fixture frameworks need their Resources and Versions/Current links so backend discovery works; the gate uses the virtual X display and opens no user windows.
