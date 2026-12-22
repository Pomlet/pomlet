# Mouse event factory metadata

NSEvent's public mouse and enter/exit factories preserve their supplied event number and timestamp. Mouse events also preserve supplied pressure. Numeric window numbers are stored directly; they are not treated as Objective-C object addresses.

The implementation uses existing NSEvent timestamp/window fields and appends private mouse-subclass storage. All five base fields and six existing mouse fields retain their offsets. The x86_64 base class size remains 56 bytes; the mouse class size grows from 104 to 116 bytes, with event number at offset 104 and pressure at 112. The legacy i386 slice has no modern class/ivar metadata to inspect. Keyboard events and backend event serialization are outside this change.

Build the public SDK control `tests/appkit/MouseEventMetadata.m` with `tools/build-mouse-event-metadata-test`. It creates three mouse events, two tracking events and one event with a nonzero numeric window number. It checks exact metadata and existing location/modifiers/click count/tracking/user data without creating an application or window.

## Evidence

The same SDK binary passes all six controls on native macOS and Darling. Without the stored event number, Darling raises an uncaught unrecognized-selector exception for `-[NSEvent eventNumber]` on a mouse event. Related controls also pass: ButtonMouseRoute's center/outside/update cases, EventQueue's retained-unmatched/peek/FIFO checks, and ClickRegression's supplied-timestamp gesture checks (four single-click actions, two double-click actions, drag rejection, weak target lifetime, enabled state, transfer and detach). Native unshown SwiftUI button action behavior is not used as the metadata oracle.

Both slices retain all existing export names and flags, imports and dependencies. The x86_64 slice adds only the two appended ivar exports; i386 exports are unchanged. These checks do not prove editing.
