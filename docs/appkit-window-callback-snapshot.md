# Window callback traversal

NSApplication broadcasts display, update, screen-placement, activation, hide,
show and attention callbacks over a retained copy of its window registry.
A callback may register another window without changing the recipients of the
current pass. Each pass, including a nested pass, takes its own snapshot.
Snapshot ownership also keeps existing recipients alive until dispatch finishes;
`@finally` releases it when a callback throws.

The public `windows` getter and retain-count-based released-window pruning remain
unchanged. Pruning during a broadcast defers collection of recipients held by the
snapshot until a later pruning pass. Argument-bearing indexed traversals such as
`miniaturizeAll:` and `setMainMenu:` are outside this focused change.

## Verification

Build the Darling implementation regression with
`tools/build-window-callback-snapshot-test <output-directory>` using the configured
Darwin cross compiler and SDK. Run `WindowCallbackSnapshot-owned-test` with the
AppKit provider under test in the existing Darling test environment.

The fixture allocates NSApplication without its display-creating initializer,
sets its private window registry using the Objective-C runtime, and registers
synthetic NSObject callback recipients. It exercises the real application
broadcast and pruning methods without creating windows, activating the app or
posting input. This is an internal implementation regression, not a native SDK
parity control.

Both display and update checks require original-recipient order, deferral of new
recipients to the next pass, safe pruning during callbacks, and snapshot cleanup
after an exception. A nested broadcast must visit its own current registry.

The canonical AppKit baseline failed during the first update callback after
pruning deallocated its pending B recipient. The candidate passed both callback
and exception suites and the nested-recipient-order check. The baseline relink
was byte identical to the canonical provider; only NSApplication.m.o changed
among 334 linked AppKit objects (335 cached objects). Both slices retain their exported symbols, import flags,
existing exported ivar offsets and library dependencies.

Word's earlier mutation error was verified to involve NSApplication's actual
window registry. The precise Word callback callsite is not yet captured. These
controls prove safe traversal of the changed broadcasts; they do not prove Word
startup, input, editing or save/reopen is fixed.
