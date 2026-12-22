# Hosting root coordinates

NSHostingController uses a private NSView subclass whose isFlipped getter returns
true, matching the native public root-view contract. The existing root mounting,
measurement and update paths remain unchanged. No global graphics transform,
layer projection or popup-width clamp is introduced.

The native offscreen SDK fixture verifies the public getter, raw view-coordinate
row ordering and 24-point separation. It renders two owned NSViewRepresentable
markers into an explicit bitmap through public displayIgnoringOpacity and checks
opaque red and blue pixels at their native raw-buffer locations. A direct CG
control records raw row0 as logical top (blue rectangle at Y90) and row99 as
logical bottom (red at Y0), avoiding a second Y inversion during sampling.

`tools/build-hosting-root-flip-test OUTPUT` builds the public fixture. Native
control passes root=true, rows 28/52 and red/blue alpha255. A plain unflipped
root fails the public root flag; the flipped root reports native-identical
root=true and rows 28/52 and passes the strict bitmap check. That bitmap check
also depends on correct Swift symbol ownership: without it, both roots produce
transparent Swift-filled pixels while C NSRectFill and CG controls render
correctly. Root orientation does not cause that paint failure.

Root orientation is independent of the content-shape group distribution in
`docs/swiftui-content-shape-groups.md`, and does not address a wrapper whose
authored minimum width exceeds its window. A native SDK comparison shows
NSHostingController defaults to sizingOptions.standardBounds (raw 7), with
fitting/intrinsic size 1064x810 for a control with minWidth 1064 and minHeight
810; `docs/swiftui-hosting-sizing.md` covers that API. No native GUI, desktop
capture or pointer input is used in this fixture.
