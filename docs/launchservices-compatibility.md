# LaunchServices and deferred drawing controls

`tools/build-launchservices-compat-tests` compiles two Debug clients against the macOS SDK. Run `DrawingHandler-sdk-test` and `ItemInfo-sdk-test` in a disposable Darling prefix with the candidate frameworks. `DrawingHandler-sdk-test bitmap-control` checks existing bitmap image rendering independently. ItemInfo creates and removes its own temporary files and requires the existing LaunchServices database containing the txt mapping; it never launches an application.

DrawingHandler checks deferred callbacks, copied block ownership, BOOL failure propagation, rejected blank caches, noncached repeated draws, intrinsic callback rectangles, actual pixels, and flipped callback contexts. ItemInfo checks requested fields, actual filesystem kinds, missing/nonfile errors, nullable owned CFError outputs, known UTI tag round-trips, truthful unknown UTI results, and invalid launch inputs.

These providers remain partial. Item info does not guess application/package metadata. Unknown dynamic UTIs return NULL; dynamic encoding/conformance is not implemented. Generic NSImage `respectFlipped` and hints policies remain unsupported; callback invocation does not prove complete destination flipping. Document delivery to an explicit appURL remains unsupported. These fixture results do not establish Word rendering or input correctness.
