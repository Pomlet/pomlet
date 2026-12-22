# Input-context character-coordinate invalidation

`NSTextInputContext.invalidateCharacterCoordinates` notifies the text input
system that position-related information changed. The public declaration
exists, and the direct keyboard backend intentionally performs no work: it stores
no character-coordinate cache and has no positioned input-method candidate UI.
No client query, insertion, marked-text callback, state or ownership change is
invented. The X11 input style remains preedit/status Nothing.

The [public Apple contract](https://developer.apple.com/documentation/appkit/nstextinputcontext/invalidatecharactercoordinates())
and the pinned SDK header define an invalidation notification. The restricted
native control establishes that an inactive, windowless context performs no
client callbacks or geometry queries when invalidated repeatedly. It also proves
that insertion, reentrant invalidation, command delivery and client lifetime
remain correct. This does not establish active IME/candidate-window support.

`tools/build-text-input-client-tests OUTPUT_DIRECTORY` builds the public SDK
`TextInputCoordinates-sdk-test` and the Darling-specific
`TextInputCoordinates-darling-test` alongside existing text-input fixtures. Both
new controls create only an NSObject client and input context: no application,
window, activation or posted event. The latter additionally checks nil and
zeroed dead clients, without imposing those calls as a native SDK contract.

An AppKit without the declaration throws an unrecognized-selector exception,
which applications can hit during window resize. The corrected provider passes
the shared SDK and additional Darling controls. Both architectures retain
exports, imports and dependencies; all ivar offsets are unchanged, including the
x64 context's 16-byte size and weak client at +8. Active IME and candidate-window
behavior remain unproved.
