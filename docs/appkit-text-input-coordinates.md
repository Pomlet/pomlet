# Input-context character-coordinate invalidation

`NSTextInputContext.invalidateCharacterCoordinates` notifies the text input
system that position-related information changed. The public declaration now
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

Baseline AppKit `276dcb49…` throws the same unrecognized selector reported during
the actual Word dialog resize. The candidate passes the shared SDK and additional
Darling controls. Its cache relinks byte exactly to that baseline; only
NSTextInput.m.o changes among the 335 cached objects (334 linked, one unused).
Both architectures retain exports, imports and dependencies; all ivar offsets
are unchanged, including the x64 context's 16-byte size and weak client at +8.

The parent relaunched Word 16.113.1 with AppKit `81a77d5b…`. Its actual modal
dialog resized from 580×672 to 640×720, redrew and remained alive. A guarded
observer for `invalidateCharacterCoordinates` was ready but recorded zero hits
before detach, so exact callback replay remains unproved. Active IME and
candidate-window behavior also remain unproved.
