# Darling Button mouse routing

ButtonMouseRoute checks Darling's owned hidden-window workflow using a public
SDK SwiftUI Button directly, inside GeometryReader, and inside a vertical
ScrollView with GeometryReader. It queues its own mouse-up and delivers matching
mouse-down through NSWindow.sendEvent. Normal control tracking may consume the
release; otherwise the fixture validates the unique click number, timestamp,
type, window number and coordinates before dispatching a remaining release.

Each center click must invoke the current action exactly once; outside clicks
must not. Updating the hosting root must replace the handler. Windows remain
unshown: no performClick substitute, orderFront, focus change or document input.
The fixture has a 25-second watchdog and flushed stage markers.

After assigning contentViewController it explicitly sets the 200×120 window frame
using public setFrame(display:false). Earlier standalone setup left a zero-sized
background and hit nothing. This did not demonstrate a Word routing failure.
Native hidden events can lack event.window association, and postEvent can copy
an event. Neither object identity nor window association is a release guard.

The diagnostic precursor and initial cleaned fixture passed all three cases on
Darling. The final field-validated fixture initially exposed the missing public
NSEvent_mouse.eventNumber getter in Darling; a separate primitive SDK/native
factory-metadata fixture verifies that API correction. The final field-validated
fixture passes all three cases with AppKit163738 and the typed Swift providers.

Native execution of the same hidden SwiftUI test passed the field-validation
guard but did not invoke the center action. Synthetic input to an unshown native
SwiftUI window has not established a supported behavioral oracle. This fixture
therefore proves a Darling workflow only, not native input parity or a native
button-routing regression. The primitive factory fixture provides native event
metadata evidence independently. No product event routing is changed here.

Use tools/build-swiftui-button-mouse-test with POMLET_SWIFT_MODE=build or
build-tests and the existing Darwin Swift build environment. The thin builder
only compiles and explicitly rejects verify mode; its default is build on both
Linux and macOS. Run the executable separately in Darling with the current
canonical typed-provider insertion environment and a 35-second external timeout.
The existing build-swiftui-runtime build-tests mode also discovers the SDK file.

## Word popup observation

A later bounded trace of Word 16.113.4 followed a neutral X11 press/release on the
“Compare plans below” control through X11 event conversion, NSApplication,
NSWindow hit testing, NativeButtonView tracking, and the SwiftUI `pressed:` action.
The content then scrolled approximately 645 pixels, verified by before/after view
coordinates and native captures. No pointer movement or workspace activation was
used. This proves this actual control's action and scrolling route, not all input
or native Mac input parity.

The separate “Compare benefits with your free plan” text is a heading with no
button ancestor. Several real controls overflow the narrow popup's visible area;
that layout defect must not be diagnosed as a generic failure to deliver clicks.
Evidence is in `/tmp/pomlet-session-input830`.
