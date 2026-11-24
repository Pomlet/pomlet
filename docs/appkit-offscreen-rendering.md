# Explicit-context view rendering

`displayRectIgnoringOpacity:inContext:` draws a view and its visible descendants into the supplied graphics context. It intersects drawing bounds, applies existing path and alpha mask hooks, preserves child coordinate transforms, and groups fractional view opacity. It explicitly restores the previous current context, including nil, without modifying the caller's context stack. Window focus also applies ancestor alpha masks; unavailable mask images clip to transparency.

`tests/appkit/ViewOffscreenPixels.m` passes on native macOS and Darling. Actual bitmap pixels verify detached child translation, draw alpha, view opacity, an existing fractional mask combined with child opacity (alpha32), hidden-child suppression, and restoration of the initial current context. Window focus mask integration and SwiftUI mounting have separate gates.
