# Tap gestures and help

The exact SDK opaque APIs `onTapGesture(count:perform:)` and
`help<S: StringProtocol>` retain their action and text and mount their child.
The Text and localized-key help overloads are also available.

Tap uses NSClickGestureRecognizer attached to the actual mounted child view.
Updates preserve child and recognizer identity, replace the action and click
count, and disable nonpositive counts. Removal detaches the recognizer, clears
its weak target/delegate and releases the callback. Content-shape hit testing
continues through the existing view tree.

Passive text and image controls accept taps. Active controls retain their own
mouse handling because the tap delegate declines them. Native SwiftUI synthetic
control-event experiments were inconclusive, so native gesture priority parity
is not claimed. Full gesture arbitration, touch input, and replay of failed
delayed mouse gestures remain unsupported in the AppKit backend.

Help sets the actual NSView tooltip and restores the previous tooltip during
replacement or teardown. Rich help Text is displayed as plain tooltip text.
An isolated X11 hover fixture is required to prove popup display separately
from the Swift API's tooltip getter and lifetime checks.

The owned fixture checks real NSWindow mouse events, count/action updates,
child identity, recognizer ownership, help replacement/restoration and ARC.
The SDK fixture checks opaque API construction, copies and mounting; on Darling
it also checks click delivery and the mounted tooltip. Native synthetic SwiftUI
click delivery is inconclusive and is not used as a parity assertion.
