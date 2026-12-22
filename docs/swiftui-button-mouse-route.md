# Darling Button mouse routing

`tests/swiftui-sdk/ButtonMouseRoute.swift` checks Darling's owned hidden-window workflow using a public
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
using public setFrame(display:false); without it the background stays zero-sized
and the clicks hit nothing.
Native hidden events can lack event.window association, and postEvent can copy
an event. Neither object identity nor window association is a release guard.

The field validation depends on the public NSEvent eventNumber getter for mouse
events; a separate primitive SDK/native factory-metadata fixture verifies that
API. The fixture passes all three cases in Darling.

Native execution of the same hidden SwiftUI test passed the field-validation
guard but did not invoke the center action. Synthetic input to an unshown native
SwiftUI window has not established a supported behavioral oracle. This fixture
therefore proves a Darling workflow only, not native input parity or a native
button-routing regression. The primitive factory fixture provides native event
metadata evidence independently. No product event routing is changed here.

Use `tools/build-swiftui-button-mouse-test` with POMLET_SWIFT_MODE=build or
build-tests and the existing Darwin Swift build environment. The thin builder
only compiles and explicitly rejects verify mode; its default is build on both
Linux and macOS. Run the executable separately in Darling with a 35-second
external timeout. The existing `tools/build-swiftui-runtime` build-tests mode also
discovers the SDK file.

Several controls of a narrow popup can overflow its visible area; such a layout
defect must not be diagnosed as a generic failure to deliver clicks.
