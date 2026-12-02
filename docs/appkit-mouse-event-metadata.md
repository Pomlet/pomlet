# Mouse event factory metadata

NSEvent's public mouse and enter/exit factories preserve their supplied event number and timestamp. Mouse events also preserve supplied pressure. Numeric window numbers are stored directly; they are not treated as Objective-C object addresses.

The implementation uses existing NSEvent timestamp/window fields and appends private mouse-subclass storage. All five base fields and six existing mouse fields retain their offsets. The x86_64 base class size remains 56 bytes; the mouse class size grows from 104 to 116 bytes, with event number at offset 104 and pressure at 112. The legacy i386 slice has no modern class/ivar metadata to inspect. Keyboard events and backend event serialization are outside this change.

Build the unchanged public SDK control with `tools/build-mouse-event-metadata-test`. It creates three mouse events, two tracking events and one event with a nonzero numeric window number. It checks exact metadata and existing location/modifiers/click count/tracking/user data without creating an application or window.

## Evidence

The same SDK binary passed all six controls on native macOS. The canonical ec91 AppKit baseline raised an uncaught unrecognized-selector exception for NSEvent_mouse.eventNumber. Private candidate 16373881273b passed the unchanged fixture. Existing hidden ButtonMouseRoute controls passed all three center/outside/update cases, and EventQueue retained-unmatched/peek/FIFO passed. Fresh SDK ClickRegression also passed its supplied-timestamp gesture controls: four single-click actions, two double-click actions, drag rejection, weak target lifetime, enabled state, transfer and detach. Its mapped window was covered by an pomlet workspace rule with focus suppressed; no test windows remained. Native unshown SwiftUI button action behavior is not used as the metadata oracle.

The cached baseline relink is byte-exact ec91f9b9. Of 334 resolved object inputs, 333 are unchanged; only NSEvent_mouse.m.o is replaced. Both slices retain all existing export names and flags, imports and dependencies. The x86_64 slice adds only the two appended ivar exports (3498 to 3500); i386 exports remain 1536. These checks do not prove Word editing.
