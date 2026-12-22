# Programmatic resizing of fixed-size X11 windows

Nonresizable windows advertise equal minimum and maximum dimensions through WM_NORMAL_HINTS. A programmatic frame-size change now updates these fixed constraints before sending XMoveResizeWindow. Initialization and style changes use the same private helper. Resizable styles continue to clear fixed constraints; decoration, state, and backing invalidation behavior is retained. Hint values use the existing native dimension normalization and are bounded to INT_MAX because XSizeHints fields are signed.

## Verification

`tools/build-x11-size-hints-tests OUTPUT_DIRECTORY` builds an owned backend component fixture using the public SDK and installed X11 headers. It creates a hidden, unordered window, queries actual WM_NORMAL_HINTS and X geometry on the backend connection, and checks 580x672 → 1064x900 → 580x672 plus resizable/fixed style transitions. Managed ConfigureRequest handling is asynchronous: after each strict hint check, the fixture polls XGetGeometry at most 100 times with 10 ms sleeps and requires the actual requested dimensions within that bound. It does not order/display the window or pump application events. An immediate geometry equality was not a supported managed-window contract. The previous backend fails the grow check because its fixed hints remain 580x672; this change passes all checks.

A mapped grow test still fails with this change: initial pixels match, but growing the original window produces a surface-length mismatch. External X11 inspection shows updated 1064x900 hints with actual geometry still 580x672. A separate diagnostic backend recorded the client grow request and a 1064x900 ConfigureNotify, followed by server-side 580x672 ConfigureNotify events without another client resize request. This fix alone is insufficient for mapped resizing.

The component test does not establish compositor acceptance or mapped repaint behavior. No native window lifecycle equivalence is claimed. No automatic float/tile toggles are introduced.
